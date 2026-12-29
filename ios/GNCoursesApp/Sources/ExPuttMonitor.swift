#if canImport(GNExPutt)
import Foundation
import Combine
import GNExPutt

private struct ExPuttPayload: Decodable {
    let type: String
    let message: String?
    let packetID: Int?
    let comment: String?
    let ip: String?
    let firmware: String?
    let launchDirectionDeg: Double?
    let ballSpeedMps: Double?
    let putterSpeedMpsUnconfirmed: Double?
    let putterPathDeg: Double?
    let faceAngleDeg: Double?
    let raw: [Double]?
}

private struct ExPuttConnectResult: @unchecked Sendable {
    let session: OpaquePointer?
    let error: String?
}

/// Owns the ExPutt local-network connection. Discovery and protocol framing are
/// handled by the pinned threeputt Rust library through a small C ABI.
@MainActor
final class ExPuttMonitor: ObservableObject {
    @Published private(set) var status = "Niet verbonden"
    @Published var ipAddress = UserDefaults.standard.string(forKey: "gn.exputt.ip") ?? ""
    @Published private(set) var firmware: String?
    @Published private(set) var latestPutt: PuttRecord?
    @Published private(set) var errorText: String?
    @Published private(set) var lastEventAt: Date?
    @Published private(set) var lastEventType: String?
    @Published private(set) var lastUnknownEvent: String?
    @Published private(set) var isDiscovering = false
    @Published private(set) var isConnected = false
    @Published private(set) var isReady = false
    @Published private(set) var isLeftHanded = UserDefaults.standard.bool(forKey: "gn.exputt.leftHanded")

    var onPutt: ((PuttRecord) -> Void)?

    private var session: OpaquePointer?
    private var pollTask: Task<Void, Never>?
    private var operationTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var userStopped = true
    private var reconnectAttempts = 0

    func discoverAndConnect() {
        stop()
        userStopped = false
        reconnectTask?.cancel()
        errorText = nil
        isDiscovering = true
        status = "ExPutt zoeken op lokaal wifi-netwerk…"

        operationTask = Task {
            if !ipAddress.isEmpty, await connect(to: ipAddress) {
                isDiscovering = false
                return
            }
            guard !userStopped, !Task.isCancelled else {
                isDiscovering = false
                return
            }

            let result = await Task.detached(priority: .userInitiated) { () -> String in
                guard let pointer = gn_exputt_discover(8_000) else {
                    return "{\"type\":\"error\",\"message\":\"Geen antwoord van de ontdekkingsservice.\"}"
                }
                defer { gn_exputt_free_string(pointer) }
                return String(cString: pointer)
            }.value

            isDiscovering = false
            guard !userStopped, !Task.isCancelled else { return }
            guard let data = result.data(using: .utf8),
                  let payload = try? JSONDecoder().decode(ExPuttPayload.self, from: data) else {
                status = "Geen ExPutt gevonden"
                errorText = "Ongeldige reactie tijdens ExPutt-ontdekking."
                return
            }

            switch payload.type {
            case "discovered":
                guard let ip = payload.ip else {
                    status = "Geen ExPutt gevonden"
                    errorText = "De ExPutt-beacon bevat geen geldig IP-adres."
                    return
                }
                ipAddress = ip
                UserDefaults.standard.set(ip, forKey: "gn.exputt.ip")
                firmware = payload.firmware
                _ = await connect(to: ip)
            case "timeout":
                status = "ExPutt niet gevonden"
                errorText = "Controleer of de ExPutt RG in Mobile Mode staat en op hetzelfde wifi-netwerk zit."
            default:
                status = "Ontdekken mislukt"
                errorText = payload.message ?? "Onbekende netwerkfout."
            }
        }
    }

    func connectManually() {
        stop()
        userStopped = false
        reconnectTask?.cancel()
        let address = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            errorText = "Vul het IP-adres van de ExPutt RG in."
            return
        }
        UserDefaults.standard.set(address, forKey: "gn.exputt.ip")
        operationTask = Task { _ = await connect(to: address) }
    }

    func setHandedness(left: Bool) {
        isLeftHanded = left
        UserDefaults.standard.set(left, forKey: "gn.exputt.leftHanded")
        guard session != nil else { return }
        let address = ipAddress
        stop()
        userStopped = false
        operationTask = Task { _ = await connect(to: address) }
    }

    func stop() {
        userStopped = true
        operationTask?.cancel()
        operationTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        pollTask?.cancel()
        pollTask = nil
        closeSession()
        status = "Niet verbonden"
        isDiscovering = false
        isConnected = false
        isReady = false
    }

    private func connect(to address: String) async -> Bool {
        status = "Verbinden met ExPutt RG…"
        let left = isLeftHanded
        let result = await Task.detached(priority: .userInitiated) { () -> ExPuttConnectResult in
            var errorPointer: UnsafeMutablePointer<CChar>?
            let session = address.withCString {
                gn_exputt_connect($0, left ? 1 : 0, &errorPointer)
            }
            let message = errorPointer.map { String(cString: $0) }
            if let errorPointer { gn_exputt_free_string(errorPointer) }
            return ExPuttConnectResult(session: session, error: message)
        }.value

        guard !userStopped, !Task.isCancelled else {
            if let pending = result.session {
                gn_exputt_close(pending)
                gn_exputt_destroy(pending)
            }
            return false
        }
        guard let connected = result.session else {
            status = "Verbinding mislukt"
            errorText = result.error ?? "ExPutt kon geen TCP-verbinding openen."
            return false
        }

        closeSession()
        session = connected
        isConnected = true
        ipAddress = address
        UserDefaults.standard.set(address, forKey: "gn.exputt.ip")
        reconnectAttempts = 0
        errorText = nil
        lastEventAt = Date()
        status = "Verbonden — protocol initialiseren…"
        startPolling()
        return true
    }

    func findMat() {
        guard let session, isReady else {
            errorText = "Wacht tot de ExPutt RG meetklaar is."
            return
        }
        var errorPointer: UnsafeMutablePointer<CChar>?
        let result = gn_exputt_find_mat(session, &errorPointer)
        if let errorPointer {
            errorText = String(cString: errorPointer)
            gn_exputt_free_string(errorPointer)
        }
        if result == 1 {
            isReady = false
            status = "Mat opnieuw zoeken…"
            errorText = nil
        }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let session = self.session else { break }
                if let pointer = gn_exputt_poll(session) {
                    let json = String(cString: pointer)
                    gn_exputt_free_string(pointer)
                    self.consume(json)
                }
                if let lastEventAt = self.lastEventAt,
                   Date().timeIntervalSince(lastEventAt) > 15 {
                    self.connectionLost("Geen ExPutt-heartbeat ontvangen; verbinding wordt opnieuw opgebouwd.")
                    break
                }
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
    }

    private func consume(_ json: String) {
        guard let data = json.data(using: .utf8),
              let payload = try? JSONDecoder().decode(ExPuttPayload.self, from: data) else {
            errorText = "ExPutt stuurde een niet-herkenbaar bericht."
            return
        }
        lastEventAt = Date()
        lastEventType = payload.type

        switch payload.type {
        case "puttResult":
            guard let direction = payload.launchDirectionDeg,
                  let speed = payload.ballSpeedMps,
                  let raw = payload.raw else {
                errorText = "Puttbericht mist verplichte meetwaarden; er is niets opgeslagen."
                return
            }
            let putt = PuttRecord(
                launchDirectionDeg: direction,
                ballSpeedMps: speed,
                putterSpeedMpsUnconfirmed: payload.putterSpeedMpsUnconfirmed,
                putterPathDeg: payload.putterPathDeg,
                faceAngleDeg: payload.faceAngleDeg,
                rawValues: raw
            )
            latestPutt = putt
            status = "Verbonden — putt ontvangen"
            onPutt?(putt)
        case "findingMat":
            isReady = false
            status = "Mat zoeken…"
        case "matFound":
            isReady = false
            status = "Mat gevonden — meten initialiseren…"
        case "puttReady":
            isReady = true
            status = "Verbonden — meetklaar"
        case "ballDetected":
            isReady = false
            status = "Bal gedetecteerd"
        case "heartbeat":
            if status == "Verbonden — protocol initialiseren…" { status = "Verbonden — wachten op mat" }
        case "error":
            connectionLost(payload.message ?? "De ExPutt-verbinding is verbroken.")
        case "unknown":
            // Keep the most recent unrecognized packet for diagnostics, never as a measurement.
            lastUnknownEvent = [payload.packetID.map(String.init), payload.comment].compactMap { $0 }.joined(separator: " · ")
        default:
            break
        }
    }

    private func connectionLost(_ message: String) {
        errorText = message
        status = "Verbinding verbroken — opnieuw verbinden…"
        pollTask?.cancel()
        pollTask = nil
        closeSession()
        guard !userStopped, reconnectTask == nil else { return }

        reconnectTask = Task {
            let delays: [UInt64] = [2, 4, 8, 15, 15]
            for delay in delays {
                if Task.isCancelled || userStopped { break }
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled || userStopped { break }
                reconnectAttempts += 1
                if await connect(to: ipAddress) {
                    reconnectTask = nil
                    return
                }
            }
            if !userStopped {
                status = "Opnieuw zoeken naar ExPutt…"
                isDiscovering = true
                let discovery = await Task.detached(priority: .userInitiated) { () -> String in
                    guard let pointer = gn_exputt_discover(8_000) else { return "{\\"type\\":\\"timeout\\"}" }
                    defer { gn_exputt_free_string(pointer) }
                    return String(cString: pointer)
                }.value
                isDiscovering = false
                guard !Task.isCancelled, !userStopped else {
                    reconnectTask = nil
                    return
                }
                if let data = discovery.data(using: .utf8),
                   let payload = try? JSONDecoder().decode(ExPuttPayload.self, from: data),
                   payload.type == "discovered",
                   let newAddress = payload.ip {
                    ipAddress = newAddress
                    firmware = payload.firmware
                    UserDefaults.standard.set(newAddress, forKey: "gn.exputt.ip")
                    if await connect(to: newAddress) {
                        reconnectTask = nil
                        return
                    }
                }
            }
            reconnectTask = nil
            if !userStopped { status = "Niet verbonden — controleer ExPutt en wifi." }
        }
    }

    private func closeSession() {
        guard let session else { return }
        gn_exputt_close(session)
        gn_exputt_destroy(session)
        self.session = nil
        isConnected = false
        isReady = false
    }
}

#endif
