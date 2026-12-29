import SwiftUI
import R10Kit
import AudioToolbox

#if !SWIFT_PACKAGE
extension Bundle {
    static var module: Bundle { .main }
}
#endif

@main
struct GNCoursesApp: App {
    @StateObject private var monitor = R10Monitor()
    #if canImport(GNExPutt)
    @StateObject private var exputt = ExPuttMonitor()
    #endif
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(monitor)
                #if canImport(GNExPutt)
                .environmentObject(exputt)
                .task {
                    monitor.start()
                    exputt.onPutt = { [weak monitor] putt in monitor?.recordPutt(putt) }
                }
                #else
                .task { monitor.start() }
                #endif
                .preferredColorScheme(.dark)
        }
    }
}

enum MeasurementProvenance: String, Codable {
    case measured
    case derived
    case estimated
    case unconfirmed
    case unavailable
}

struct MetricReading: Codable {
    let value: Double?
    let unit: String
    let provenance: MeasurementProvenance
    let sourceDetail: String?
    static func unavailable(_ unit: String) -> MetricReading {
        MetricReading(value: nil, unit: unit, provenance: .unavailable, sourceDetail: nil)
    }
}

struct ShotRecord: Identifiable, Codable {
    let id: String
    var sessionID: String? = nil
    let deviceShotID: UInt32?
    let capturedAt: Date
    let device: String
    let shotType: String
    let clubSpeed: MetricReading
    let ballSpeed: MetricReading
    let launchAngle: MetricReading
    let launchDirection: MetricReading
    let totalSpin: MetricReading
    let spinAxis: MetricReading

    static func make(from event: R10ShotEvent, sessionID: String? = nil) -> ShotRecord {
        let m = event.metrics
        let spinDetail = m.ballMetrics?.spinCalcType?.displayName
        let spinProvenance: MeasurementProvenance = m.ballMetrics?.spinCalcType == .measured ? .measured : (m.ballMetrics?.totalSpin == nil ? .unavailable : .derived)
        let deviceID = m.shotId
        let stableID = "r10-\(UUID().uuidString)"
        return ShotRecord(
            id: stableID,
            sessionID: sessionID,
            deviceShotID: deviceID,
            capturedAt: event.wallClockImpactAt,
            device: "Garmin Approach R10",
            shotType: m.shotType == .practice ? "practice" : (m.shotType == .normal ? "ballStrike" : "unknown"),
            clubSpeed: reading(m.clubMetrics?.clubHeadSpeed, unit: "m/s"),
            ballSpeed: reading(m.ballMetrics?.ballSpeed, unit: "m/s"),
            launchAngle: reading(m.ballMetrics?.launchAngle, unit: "deg"),
            launchDirection: reading(m.ballMetrics?.launchDirection, unit: "deg"),
            totalSpin: reading(m.ballMetrics?.totalSpin, unit: "rpm", provenance: spinProvenance, sourceDetail: spinDetail),
            spinAxis: reading(m.ballMetrics?.spinAxis, unit: "deg", provenance: spinProvenance, sourceDetail: spinDetail)
        )
    }

    static func reading(_ value: Float?, unit: String, provenance: MeasurementProvenance = .measured, sourceDetail: String? = "R10") -> MetricReading {
        guard let value, value.isFinite else { return .unavailable(unit) }
        return MetricReading(value: Double(value), unit: unit, provenance: provenance, sourceDetail: sourceDetail)
    }
}

struct ShotHistoryStore {
    private let fileName = "GNShotHistory-v1.json"
    private let directoryURL: URL

    init(directoryURL: URL? = nil) {
        self.directoryURL = directoryURL ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var fileURL: URL { directoryURL.appendingPathComponent(fileName) }

    func load() throws -> [ShotRecord] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([ShotRecord].self, from: data)
    }

    func save(_ shots: [ShotRecord]) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(shots)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
}

@MainActor
final class R10Monitor: ObservableObject {
    @Published private(set) var phase = "Nog niet gestart"
    @Published private(set) var battery: Int?
    @Published private(set) var deviceInfo: R10DeviceInfo?
    @Published private(set) var shots: [ShotRecord] = []
    @Published private(set) var putts: [PuttRecord] = []
    @Published private(set) var errorText: String?
    @Published private(set) var storageAvailable = false
    @Published private(set) var isR10ReleasedForAwesomeGolf = UserDefaults.standard.bool(forKey: "gn.r10.releasedForAwesomeGolf")
    @Published private(set) var sessions: [GolfSession] = []
    @Published private(set) var activeSession: GolfSession?
    @Published private(set) var sessionError: String?
    private let connection = R10Connection()
    private lazy var device = R10Device(connection: connection)
    private let historyStore = ShotHistoryStore()
    private let sessionStore = SessionHistoryStore()
    private var database: LocalGolfDatabase?
    private var tasks: [Task<Void, Never>] = []
    private var started = false
    private var transportStarted = false
    private var seenShotIDs = Set<UInt32>()
    private var wasReady = false

    func start() {
        guard !started else { return }
        started = true
        do {
            let store = try LocalGolfDatabase()
            database = store

            // One-time, non-destructive import from the earlier JSON prototype.
            // Do not touch legacy files once the corresponding SQLite table has data.
            if try store.loadShots().isEmpty {
                let legacyShots = try historyStore.load()
                if !legacyShots.isEmpty { try store.saveShots(legacyShots) }
            }
            if try store.loadSessions().isEmpty {
                let legacySessions = try sessionStore.load()
                if !legacySessions.isEmpty { try store.saveSessions(legacySessions) }
            }

            shots = try store.loadShots()
            putts = try store.loadPutts()
            sessions = try store.loadSessions()

            // An app termination closes an unfinished session rather than silently resuming it.
            let now = Date()
            for index in sessions.indices {
                if sessions[index].isActive { sessions[index].endedAt = now }
                let linkedShots = shots.filter { $0.sessionID == sessions[index].id }
                let linkedPutts = putts.filter { $0.sessionID == sessions[index].id }
                // Both histories are capped; never reduce saved lifetime totals.
                sessions[index].shotCount = max(sessions[index].shotCount, linkedShots.count + linkedPutts.count)
                let latestActivity = (linkedShots.map(\.capturedAt) + linkedPutts.map(\.receivedAt)).max()
                if let latestActivity {
                    sessions[index].lastShotAt = max(sessions[index].lastShotAt ?? .distantPast, latestActivity)
                }
            }
            try store.saveSessions(sessions)
            storageAvailable = true
        } catch {
            storageAvailable = false
            errorText = "Lokale SQLite-opslag kon niet worden geopend of hersteld: \(error.localizedDescription)"
            phase = "Lokale opslag niet beschikbaar"
            return
        }

        if isR10ReleasedForAwesomeGolf {
            phase = "R10 vrijgegeven voor Awesome Golf"
        } else {
            startR10Transport()
        }
    }

    private func startR10Transport() {
        guard storageAvailable, !transportStarted else { return }
        transportStarted = true
        phase = "Garmin R10 starten…"

        tasks.append(Task {
            await device.start()
            for await next in connection.phases {
                if Task.isCancelled { break }
                await device.notifyPhaseChange(next)
                if next == .ready {
                    self.seenShotIDs.removeAll()
                    if !self.wasReady { AudioServicesPlaySystemSound(1007) }
                    self.wasReady = true
                } else {
                    self.wasReady = false
                }
                self.phase = Self.label(next)
            }
        })
        tasks.append(Task {
            for await event in device.shotEvents {
                if Task.isCancelled { break }
                let record = ShotRecord.make(from: event, sessionID: self.activeSession?.id)
                if let deviceID = record.deviceShotID {
                    guard self.seenShotIDs.insert(deviceID).inserted else {
                        self.errorText = "Dubbele R10-slag-ID \(deviceID) binnen dezelfde verbinding genegeerd."
                        continue
                    }
                }
                var updatedSession: GolfSession?
                var updatedSessions = self.sessions
                if let sessionID = record.sessionID,
                   let index = updatedSessions.firstIndex(where: { $0.id == sessionID }) {
                    updatedSessions[index].shotCount += 1
                    updatedSessions[index].lastShotAt = record.capturedAt
                    updatedSession = updatedSessions[index]
                }
                do {
                    guard let database = self.database else {
                        throw LocalGolfDatabaseError.open("Database is niet beschikbaar")
                    }
                    try database.recordShot(record, updatedSession: updatedSession)
                    self.shots.insert(record, at: 0)
                    self.shots = Array(self.shots.prefix(500))
                    if let updatedSession {
                        self.sessions = updatedSessions
                        self.activeSession = updatedSession
                    }
                    self.errorText = nil
                } catch {
                    self.errorText = "Slag ontvangen, maar lokaal opslaan mislukte: \(error.localizedDescription)"
                }
            }
        })
        tasks.append(Task {
            for await value in connection.batteryUpdates {
                if Task.isCancelled { break }
                self.battery = value
            }
        })
        tasks.append(Task {
            for await info in connection.deviceInfoUpdates {
                if Task.isCancelled { break }
                self.deviceInfo = info
            }
        })
        tasks.append(Task {
            for await issue in device.errors {
                if Task.isCancelled { break }
                self.errorText = "R10-melding: \(String(describing: issue.code ?? .unknown))"
            }
        })
        tasks.append(Task { await connection.start() })
    }

    func releaseR10ForAwesomeGolf() async {
        guard storageAvailable else {
            errorText = "Lokale opslag is niet beschikbaar; R10 kan niet veilig worden vrijgegeven."
            return
        }
        let stoppingTasks = tasks
        for task in stoppingTasks { task.cancel() }
        tasks.removeAll()
        if transportStarted {
            await device.stop()
            await connection.shutdown()
        }
        for task in stoppingTasks { await task.value }
        transportStarted = false
        isR10ReleasedForAwesomeGolf = true
        UserDefaults.standard.set(true, forKey: "gn.r10.releasedForAwesomeGolf")
        seenShotIDs.removeAll()
        wasReady = false
        battery = nil
        deviceInfo = nil
        phase = "R10 vrijgegeven voor Awesome Golf"
    }

    func resumeR10InBridge() {
        guard storageAvailable else {
            errorText = "Lokale opslag is niet beschikbaar; R10 kan niet starten."
            return
        }
        isR10ReleasedForAwesomeGolf = false
        UserDefaults.standard.set(false, forKey: "gn.r10.releasedForAwesomeGolf")
        startR10Transport()
    }

    func recordPutt(_ putt: PuttRecord) {
        var record = putt
        var updatedSessions = sessions
        var updatedSession: GolfSession?
        if let activeSession,
           let index = updatedSessions.firstIndex(where: { $0.id == activeSession.id }) {
            record.sessionID = activeSession.id
            updatedSessions[index].shotCount += 1
            updatedSessions[index].lastShotAt = record.receivedAt
            updatedSession = updatedSessions[index]
        }
        do {
            guard let database else { throw LocalGolfDatabaseError.open("Database is niet beschikbaar") }
            try database.recordPutt(record, updatedSession: updatedSession)
            putts.insert(record, at: 0)
            putts = Array(putts.prefix(500))
            if let updatedSession {
                sessions = updatedSessions
                self.activeSession = updatedSession
            }
            sessionError = nil
        } catch {
            sessionError = "Putt ontvangen, maar lokaal opslaan mislukte: \(error.localizedDescription)"
        }
    }

    func startSession() {
        guard activeSession == nil else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "nl_NL")
        formatter.dateFormat = "dd-MM-yyyy HH:mm"
        let session = GolfSession(name: "Sessie \(formatter.string(from: Date()))")
        sessions.insert(session, at: 0)
        activeSession = session
        do {
            guard let database else { throw LocalGolfDatabaseError.open("Database is niet beschikbaar") }
            try database.saveSessions(sessions)
            sessionError = nil
        } catch {
            sessions.removeAll { $0.id == session.id }
            activeSession = nil
            sessionError = "Sessie kon niet worden gestart: \(error.localizedDescription)"
        }
    }

    func stopSession() {
        guard let activeSession,
              let index = sessions.firstIndex(where: { $0.id == activeSession.id }) else { return }
        sessions[index].endedAt = Date()
        self.activeSession = nil
        do {
            guard let database else { throw LocalGolfDatabaseError.open("Database is niet beschikbaar") }
            try database.saveSessions(sessions)
            sessionError = nil
        } catch {
            sessions[index].endedAt = nil
            self.activeSession = sessions[index]
            sessionError = "Sessie kon niet worden afgesloten: \(error.localizedDescription)"
        }
    }

    private static func label(_ p: R10Phase) -> String {
        switch p {
        case .idle: "Gereed om te starten"
        case .bluetoothUnauthorized: "Bluetooth-toestemming ontbreekt"
        case .bluetoothOff: "Bluetooth staat uit"
        case .bluetoothUnsupported: "Bluetooth niet beschikbaar"
        case .scanning: "Zoeken naar Garmin R10…"
        case .connecting: "Verbinden met R10…"
        case .handshaking: "R10 initialiseren…"
        case .ready: "Verbonden – meetklaar"
        case .disconnected: "Verbinding verbroken"
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            HomeView().tabItem { Label("Home", systemImage: "house.fill") }
            R10Screen().tabItem { Label("Garmin R10", systemImage: "dot.radiowaves.left.and.right") }
            #if canImport(GNExPutt)
            ExPuttScreen().tabItem { Label("ExPutt RG", systemImage: "wifi") }
            #endif
        }
        .tint(Color(red: 0.72, green: 0.86, blue: 0.52))
    }
}

struct BrandHeader: View {
    var body: some View {
        HStack {
            Image("golf-nutrition-logo", bundle: .module)
                .resizable().scaledToFit().frame(maxWidth: 180, maxHeight: 52)
            Spacer()
            Text("GN GOLF BRIDGE").font(.caption.bold()).tracking(2).foregroundStyle(.secondary)
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var monitor: R10Monitor
    #if canImport(GNExPutt)
    @EnvironmentObject private var exputt: ExPuttMonitor
    #endif
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                BrandHeader()
                Text("Play the courses.\nOwn your game.")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text("Jouw golfwereld. Jouw spel. Jouw performance.")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    Text("APPARAATSTATUS").font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
                    Label(monitor.phase, systemImage: "dot.radiowaves.left.and.right")
                }.padding().frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
                NavigationLink { R10Screen() } label: {
                    Label("Garmin R10 openen", systemImage: "arrow.right")
                        .frame(maxWidth: .infinity).padding()
                }.buttonStyle(.borderedProminent)
                #if canImport(GNExPutt)
                Label("ExPutt RG: \(exputt.status)", systemImage: "wifi")
                    .font(.subheadline).foregroundStyle(.secondary)
                #endif
                Spacer()
                HStack {
                    if monitor.phase == "Verbonden – meetklaar" {
                        Text("READY")
                            .font(.caption.bold()).tracking(1)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.green.opacity(0.18), in: Capsule())
                            .foregroundStyle(.green)
                    }
                    Spacer()
                }
            }.padding().navigationBarHidden(true)
        }
    }
}

struct R10Screen: View {
    @EnvironmentObject private var monitor: R10Monitor
    var body: some View {
        NavigationStack {
            List {
                Section("Verbinding") {
                    LabeledContent("Status", value: monitor.phase)
                    if let battery = monitor.battery { LabeledContent("Batterij", value: "\(battery)%") }
                    if let model = monitor.deviceInfo?.model { LabeledContent("Model", value: model) }
                    if let fw = monitor.deviceInfo?.firmware { LabeledContent("Firmware", value: fw) }
                    if let err = monitor.errorText { Text(err).foregroundStyle(.red) }
                }
                Section("Gebruik met Awesome Golf") {
                    Text("De Garmin R10 kan maar met één apparaat tegelijk actief verbonden zijn. Awesome Golf ondersteunt de R10 rechtstreeks, maar GN Golf Bridge kan de R10 niet tegelijk uitlezen.")
                        .font(.caption).foregroundStyle(.secondary)
                    if monitor.isR10ReleasedForAwesomeGolf {
                        Label("R10 vrijgegeven voor Awesome Golf", systemImage: "checkmark.circle")
                            .foregroundStyle(.green)
                        Text("GN Golf Bridge ontvangt in deze modus geen R10-slagen. De ExPutt-verbinding is niet gegarandeerd actief wanneer deze app op de achtergrond staat.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("R10 terug naar GN Golf Bridge") {
                            Task { await monitor.resumeR10InBridge() }
                        }
                    } else {
                        Button("R10 vrijgeven voor Awesome Golf") {
                            Task { await monitor.releaseR10ForAwesomeGolf() }
                        }
                    }
                }
                Section("Trainingssessie") {
                    if let session = monitor.activeSession {
                        LabeledContent("Actief", value: session.name)
                        LabeledContent("Registraties in sessie", value: "\(session.shotCount)")
                        Button("Sessie beëindigen", role: .destructive) { monitor.stopSession() }
                    } else {
                        Button("Nieuwe sessie starten", systemImage: "play.fill") { monitor.startSession() }
                    }
                    if let error = monitor.sessionError { Text(error).foregroundStyle(.red) }
                    if !monitor.sessions.isEmpty {
                        ForEach(monitor.sessions.prefix(8)) { session in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.name).fontWeight(.medium)
                                Text("\(session.shotCount) registraties · \(session.startedAt, style: .date) · \(session.startedAt, style: .time)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Lokaal opgeslagen R10-slagen") {
                    if monitor.shots.isEmpty {
                        ContentUnavailableView("Nog geen slagen", systemImage: "figure.golf",
                            description: Text("Zet de Garmin R10 aan en wacht op de verbinding."))
                    } else {
                        ForEach(monitor.shots) { shot in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(shot.shotType == "practice" ? "Oefenswing" : "Slag")
                                        .fontWeight(.semibold)
                                    Spacer()
                                    Text(shot.capturedAt, style: .time).foregroundStyle(.secondary)
                                }
                                metric("Clubsnelheid", shot.clubSpeed)
                                metric("Balsnelheid", shot.ballSpeed)
                                metric("Launch angle", shot.launchAngle)
                                metric("Richting", shot.launchDirection)
                                metric("Spin", shot.totalSpin)
                                Text("Herkomst spin: \(shot.totalSpin.sourceDetail ?? shot.totalSpin.provenance.rawValue)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 4)
                        }
                    }
                }
            }.navigationTitle("Garmin Approach R10")
        }
    }
    @ViewBuilder private func metric(_ name: String, _ reading: MetricReading) -> some View {
        if let value = reading.value {
            LabeledContent(name, value: String(format: "%.1f %@ · %@", value, reading.unit, reading.provenance.rawValue))
        } else {
            LabeledContent(name, value: "Niet beschikbaar")
        }
    }
}
