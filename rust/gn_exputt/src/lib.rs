use std::ffi::{c_char, CStr, CString};
use std::io::Read;
use std::net::{IpAddr, SocketAddr, TcpStream};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ptr;
use std::time::{Duration, Instant};

use threeputt::{Client, Event, Hand, DEVICE_PORT};

pub struct GnExPuttSession {
    client: Client<TcpStream>,
}

fn c_string(value: String) -> *mut c_char {
    CString::new(value.replace('\0', "�"))
        .expect("interior NUL bytes were replaced")
        .into_raw()
}

fn error_json(message: impl ToString) -> String {
    serde_json::json!({"type": "error", "message": message.to_string()}).to_string()
}

#[no_mangle]
pub unsafe extern "C" fn gn_exputt_connect(
    ip_text: *const c_char,
    left_handed: u8,
    error_out: *mut *mut c_char,
) -> *mut GnExPuttSession {
    if !error_out.is_null() {
        unsafe { *error_out = ptr::null_mut(); }
    }
    if ip_text.is_null() {
        if !error_out.is_null() {
            unsafe { *error_out = c_string("Missing ExPutt IP address".to_owned()); }
        }
        return ptr::null_mut();
    }

    let result = catch_unwind(AssertUnwindSafe(|| {
        let text = unsafe { CStr::from_ptr(ip_text) }
            .to_str()
            .map_err(|error| format!("Invalid IP address text: {error}"))?;
        let ip: IpAddr = text
            .parse()
            .map_err(|error| format!("Invalid ExPutt IP address: {error}"))?;
        let address = SocketAddr::new(ip, DEVICE_PORT);
        let stream = TcpStream::connect_timeout(&address, Duration::from_secs(4))
            .map_err(|error| format!("ExPutt TCP connection failed: {error}"))?;
        stream
            .set_nonblocking(true)
            .map_err(|error| format!("Could not set non-blocking ExPutt socket: {error}"))?;
        stream
            .set_nodelay(true)
            .map_err(|error| format!("Could not configure ExPutt TCP socket: {error}"))?;
        let hand = if left_handed == 0 { Hand::Right } else { Hand::Left };
        let mut client = Client::new(stream, hand);
        client.set_camera(false);
        Ok::<_, String>(Box::into_raw(Box::new(GnExPuttSession { client })))
    }));

    match result {
        Ok(Ok(session)) => session,
        Ok(Err(error)) => {
            if !error_out.is_null() {
                unsafe { *error_out = c_string(error); }
            }
            ptr::null_mut()
        }
        Err(_) => {
            if !error_out.is_null() {
                unsafe { *error_out = c_string("Unexpected panic while connecting to ExPutt".to_owned()); }
            }
            ptr::null_mut()
        }
    }
}

#[no_mangle]
pub unsafe extern "C" fn gn_exputt_poll(session: *mut GnExPuttSession) -> *mut c_char {
    if session.is_null() {
        return c_string(error_json("ExPutt session is not connected"));
    }
    let result = catch_unwind(AssertUnwindSafe(|| {
        let session = unsafe { &mut *session };
        match session.client.poll() {
            Ok(None) => None,
            Ok(Some(Event::PuttResult(putt))) => Some(serde_json::json!({
                "type": "puttResult",
                "launchDirectionDeg": putt.launch_direction_deg,
                "ballSpeedMps": putt.ball_speed_mps,
                "putterSpeedMpsUnconfirmed": putt.club_speed_mps_unconfirmed,
                "putterPathDeg": putt.path_deg,
                "faceAngleDeg": putt.face_deg,
                "raw": putt.raw
            }).to_string()),
            Ok(Some(Event::Heartbeat)) => Some(serde_json::json!({"type":"heartbeat"}).to_string()),
            Ok(Some(Event::FindingMat)) => Some(serde_json::json!({"type":"findingMat"}).to_string()),
            Ok(Some(Event::MatFound)) => Some(serde_json::json!({"type":"matFound"}).to_string()),
            Ok(Some(Event::PuttReady)) => Some(serde_json::json!({"type":"puttReady"}).to_string()),
            Ok(Some(Event::BallDetected)) => Some(serde_json::json!({"type":"ballDetected"}).to_string()),
            Ok(Some(Event::Indicator)) => Some(serde_json::json!({"type":"indicator"}).to_string()),
            Ok(Some(Event::IndicatorOut)) => Some(serde_json::json!({"type":"indicatorOut"}).to_string()),
            Ok(Some(Event::Ack { request, comment })) => Some(serde_json::json!({
                "type":"ack", "request":request, "comment":comment
            }).to_string()),
            Ok(Some(Event::Unknown { packet_id, comment })) => Some(serde_json::json!({
                "type":"unknown", "packetID":packet_id, "comment":comment
            }).to_string()),
            Ok(Some(Event::CameraFrame(_))) => None,
            Err(error) => Some(error_json(error)),
            _ => Some(serde_json::json!({"type":"unknownEvent"}).to_string()),
        }
    }));

    match result {
        Ok(Some(value)) => c_string(value),
        Ok(None) => ptr::null_mut(),
        Err(_) => c_string(error_json("Unexpected panic while reading ExPutt data")),
    }
}


#[no_mangle]
pub unsafe extern "C" fn gn_exputt_find_mat(
    session: *mut GnExPuttSession,
    error_out: *mut *mut c_char,
) -> u8 {
    if !error_out.is_null() {
        unsafe { *error_out = ptr::null_mut(); }
    }
    if session.is_null() {
        if !error_out.is_null() {
            unsafe { *error_out = c_string("ExPutt session is not connected".to_owned()); }
        }
        return 0;
    }
    let result = catch_unwind(AssertUnwindSafe(|| {
        let session = unsafe { &mut *session };
        session.client.find_mat().map_err(|error| error.to_string())
    }));
    match result {
        Ok(Ok(())) => 1,
        Ok(Err(error)) => {
            if !error_out.is_null() { unsafe { *error_out = c_string(error); } }
            0
        }
        Err(_) => {
            if !error_out.is_null() {
                unsafe { *error_out = c_string("Unexpected panic while requesting ExPutt mat search".to_owned()); }
            }
            0
        }
    }
}

#[no_mangle]
pub unsafe extern "C" fn gn_exputt_close(session: *mut GnExPuttSession) {
    if session.is_null() { return; }
    let session = unsafe { &mut *session };
    let _ = session.client.close();
    // Flush the final protocol messages, half-close the sending direction, then
    // drain the device's final bytes so the TCP session ends cleanly.
    let _ = session.client.poll();
    let mut stream = session.client.get_ref();
    use std::net::Shutdown;
    let _ = stream.shutdown(Shutdown::Write);
    let _ = stream.set_nonblocking(false);
    let _ = stream.set_read_timeout(Some(Duration::from_millis(500)));
    let deadline = Instant::now() + Duration::from_millis(500);
    let mut buffer = [0u8; 16 * 1024];
    while Instant::now() < deadline {
        match stream.read(&mut buffer) {
            Ok(0) => break,
            Ok(_) => {}
            Err(error) if error.kind() == std::io::ErrorKind::Interrupted => {}
            Err(_) => break,
        }
    }
    let _ = stream.shutdown(Shutdown::Both);
}

#[no_mangle]
pub unsafe extern "C" fn gn_exputt_destroy(session: *mut GnExPuttSession) {
    if session.is_null() { return; }
    unsafe { drop(Box::from_raw(session)); }
}

#[no_mangle]
pub extern "C" fn gn_exputt_free_string(value: *mut c_char) {
    if value.is_null() { return; }
    unsafe { drop(CString::from_raw(value)); }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn error_messages_are_json() {
        let value = error_json("offline");
        let parsed: serde_json::Value = serde_json::from_str(&value).unwrap();
        assert_eq!(parsed["type"], "error");
        assert_eq!(parsed["message"], "offline");
    }
    #[test]
    fn invalid_ip_returns_error_without_opening_a_session() {
        let ip = CString::new("not-an-ip").unwrap();
        let mut error = ptr::null_mut();
        let session = unsafe { gn_exputt_connect(ip.as_ptr(), 0, &mut error) };
        assert!(session.is_null());
        assert!(!error.is_null());
        let message = unsafe { CStr::from_ptr(error) }.to_string_lossy().into_owned();
        assert!(message.contains("Invalid ExPutt IP address"));
        gn_exputt_free_string(error);
    }

    #[test]
    fn polling_without_a_session_returns_json_error() {
        let pointer = unsafe { gn_exputt_poll(ptr::null_mut()) };
        assert!(!pointer.is_null());
        let value: serde_json::Value =
            serde_json::from_str(unsafe { CStr::from_ptr(pointer) }.to_str().unwrap()).unwrap();
        assert_eq!(value["type"], "error");
        gn_exputt_free_string(pointer);
    }

    #[test]
    fn mat_search_without_a_session_returns_error() {
        let mut error = ptr::null_mut();
        let result = unsafe { gn_exputt_find_mat(ptr::null_mut(), &mut error) };
        assert_eq!(result, 0);
        assert!(!error.is_null());
        gn_exputt_free_string(error);
    }

}
