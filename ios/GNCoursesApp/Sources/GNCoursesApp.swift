import SwiftUI
import R10Kit

#if !SWIFT_PACKAGE
extension Bundle {
    static var module: Bundle { .main }
}
#endif

@main
struct GNCoursesApp: App {
    @StateObject private var monitor = R10Monitor()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(monitor)
                .task { monitor.start() }
                .preferredColorScheme(.dark)
        }
    }
}

enum MeasurementProvenance: String, Codable {
    case measured
    case derived
    case estimated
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
    @Published private(set) var errorText: String?
    @Published private(set) var sessions: [GolfSession] = []
    @Published private(set) var activeSession: GolfSession?
    @Published private(set) var sessionError: String?
    private let connection = R10Connection()
    private lazy var device = R10Device(connection: connection)
    private let historyStore = ShotHistoryStore()
    private let sessionStore = SessionHistoryStore()
    private var tasks: [Task<Void, Never>] = []
    private var started = false
    private var seenShotIDs = Set<UInt32>()

    func start() {
        guard !started else { return }
        started = true
        do {
            shots = try historyStore.load()
        } catch {
            errorText = "Lokale slaggeschiedenis kon niet worden gelezen: \(error.localizedDescription)"
        }
        do {
            sessions = try sessionStore.load()
            // An app termination closes an unfinished session rather than silently resuming it.
            let now = Date()
            for index in sessions.indices {
                if sessions[index].isActive { sessions[index].endedAt = now }
                let linkedShots = shots.filter { $0.sessionID == sessions[index].id }
                // Shot history is capped at 500, so reconcile upward without erasing older session totals.
                sessions[index].shotCount = max(sessions[index].shotCount, linkedShots.count)
                if let latestLinkedShot = linkedShots.map(\.capturedAt).max() {
                    sessions[index].lastShotAt = max(sessions[index].lastShotAt ?? .distantPast, latestLinkedShot)
                }
            }
            if !sessions.isEmpty { try sessionStore.save(sessions) }
        } catch {
            sessionError = "Sessies konden niet worden hersteld: \(error.localizedDescription)"
        }

        tasks.append(Task {
            await device.start()
            for await next in connection.phases {
                await device.notifyPhaseChange(next)
                if next == .ready { self.seenShotIDs.removeAll() }
                self.phase = Self.label(next)
            }
        })
        tasks.append(Task {
            for await event in device.shotEvents {
                let record = ShotRecord.make(from: event, sessionID: self.activeSession?.id)
                if let deviceID = record.deviceShotID {
                    guard self.seenShotIDs.insert(deviceID).inserted else {
                        self.errorText = "Dubbele R10-slag-ID \(deviceID) binnen dezelfde verbinding genegeerd."
                        continue
                    }
                }
                self.shots.insert(record, at: 0)
                self.shots = Array(self.shots.prefix(500))
                var shotWasPersisted = false
                do {
                    try self.historyStore.save(self.shots)
                    shotWasPersisted = true
                } catch {
                    self.errorText = "Slag ontvangen, maar lokaal opslaan mislukte: \(error.localizedDescription)"
                }
                if shotWasPersisted,
                   let sessionID = record.sessionID,
                   let index = self.sessions.firstIndex(where: { $0.id == sessionID }) {
                    self.sessions[index].shotCount += 1
                    self.sessions[index].lastShotAt = record.capturedAt
                    self.activeSession = self.sessions[index]
                    do { try self.sessionStore.save(self.sessions) }
                    catch { self.sessionError = "Slag is opgeslagen, maar sessie kon niet worden bijgewerkt: \(error.localizedDescription)" }
                }
            }
        })
        tasks.append(Task {
            for await value in connection.batteryUpdates { self.battery = value }
        })
        tasks.append(Task {
            for await info in connection.deviceInfoUpdates { self.deviceInfo = info }
        })
        tasks.append(Task {
            for await issue in device.errors {
                self.errorText = "R10-melding: \(String(describing: issue.code ?? .unknown))"
            }
        })
        Task { await connection.start() }
    }

    func startSession() {
        guard activeSession == nil else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "nl_NL")
        formatter.dateFormat = "dd-MM-yyyy HH:mm"
        let session = GolfSession(name: "Sessie \(formatter.string(from: Date()))")
        sessions.insert(session, at: 0)
        activeSession = session
        do { try sessionStore.save(sessions); sessionError = nil }
        catch {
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
        do { try sessionStore.save(sessions); sessionError = nil }
        catch {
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
            Text("GN COURSES").font(.caption.bold()).tracking(2).foregroundStyle(.secondary)
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var monitor: R10Monitor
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
                Spacer()
            }.padding().navigationBarHidden(true)
        }
    }
}

struct SessionDetailView: View {
    let session: GolfSession
    let allShots: [ShotRecord]
    private var analysis: SessionAnalysis { SessionAnalysis(session: session, allShots: allShots) }

    var body: some View {
        List {
            Section("Overzicht") {
                LabeledContent("Start", value: session.startedAt.formatted(date: .abbreviated, time: .shortened))
                if let endedAt = session.endedAt {
                    LabeledContent("Einde", value: endedAt.formatted(date: .abbreviated, time: .shortened))
                } else {
                    LabeledContent("Status", value: "Actief")
                }
                LabeledContent("Duur", value: durationText(analysis.duration))
                LabeledContent("Totaal geregistreerd", value: "\(session.shotCount)")
            }
            Section("Gemiddelde en spreiding") {
                summaryRow("Clubsnelheid", analysis.clubSpeed, unit: "m/s")
                summaryRow("Balsnelheid", analysis.ballSpeed, unit: "m/s")
                summaryRow("Launch angle", analysis.launchAngle, unit: "°")
                summaryRow("Totale spin", analysis.totalSpin, unit: "rpm")
            }
            Section("Opgeslagen slagen (maximaal 500 in algemene historie)") {
                if analysis.shots.isEmpty {
                    ContentUnavailableView("Nog geen gekoppelde slagen", systemImage: "figure.golf",
                        description: Text("Slagen worden hier getoond zodra ze tijdens deze sessie zijn opgeslagen."))
                } else {
                    ForEach(analysis.shots) { shot in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(shot.shotType == "practice" ? "Oefenswing" : "Slag")
                                    .fontWeight(.semibold)
                                Spacer()
                                Text(shot.capturedAt, style: .time).foregroundStyle(.secondary)
                            }
                            detailMetric("Clubsnelheid", shot.clubSpeed)
                            detailMetric("Balsnelheid", shot.ballSpeed)
                            detailMetric("Launch angle", shot.launchAngle)
                            detailMetric("Richting", shot.launchDirection)
                            detailMetric("Spin", shot.totalSpin)
                        }.padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Sessieanalyse")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func summaryRow(_ title: String, _ summary: ShotMetricSummary, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                Spacer()
                if let average = summary.average {
                    Text("Gem. \(average, specifier: "%.1f") \(unit)").monospacedDigit()
                } else {
                    Text("Geen metingen").foregroundStyle(.secondary)
                }
            }
            if let minimum = summary.minimum, let maximum = summary.maximum {
                Text("Laagste \(minimum, specifier: "%.1f") · Hoogste \(maximum, specifier: "%.1f") \(unit)")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func detailMetric(_ title: String, _ reading: MetricReading) -> some View {
        if let value = reading.value {
            LabeledContent(title, value: String(format: "%.1f %@ · %@", value, reading.unit, reading.provenance.rawValue))
        } else {
            LabeledContent(title, value: "Niet beschikbaar")
        }
    }

    private func durationText(_ duration: TimeInterval) -> String {
        let totalMinutes = Int(duration) / 60
        return "\(totalMinutes / 60) u \(totalMinutes % 60) min"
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
                Section("Trainingssessie") {
                    if let session = monitor.activeSession {
                        LabeledContent("Actief", value: session.name)
                        LabeledContent("Slagen in sessie", value: "\(session.shotCount)")
                        Button("Sessie beëindigen", role: .destructive) { monitor.stopSession() }
                    } else {
                        Button("Nieuwe sessie starten", systemImage: "play.fill") { monitor.startSession() }
                    }
                    if let error = monitor.sessionError { Text(error).foregroundStyle(.red) }
                    if !monitor.sessions.isEmpty {
                        ForEach(monitor.sessions.prefix(8)) { session in
                            NavigationLink {
                                SessionDetailView(session: session, allShots: monitor.shots)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(session.name).fontWeight(.medium)
                                        Spacer()
                                        Text("\(session.shotCount) slagen").foregroundStyle(.secondary)
                                    }
                                    Text("\(session.startedAt, style: .date) · \(session.startedAt, style: .time)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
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
