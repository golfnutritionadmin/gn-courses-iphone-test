import SwiftUI
import R10Kit

@main
struct GNCoursesApp: App {
    @StateObject private var monitor = R10Monitor()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(monitor)
                .task { monitor.start() }
                .preferredColorScheme(.dark)
        }
    }
}

@MainActor
final class R10Monitor: ObservableObject {
    @Published private(set) var phase = "Nog niet gestart"
    @Published private(set) var battery: Int?
    @Published private(set) var deviceInfo: R10DeviceInfo?
    @Published private(set) var shots: [ShotSummary] = []
    @Published private(set) var errorText: String?
    private let connection = R10Connection()
    private lazy var device = R10Device(connection: connection)
    private var tasks: [Task<Void, Never>] = []
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        tasks.append(Task {
            await device.start()
            for await next in connection.phases {
                await device.notifyPhaseChange(next)
                self.phase = Self.label(next)
            }
        })
        tasks.append(Task {
            for await event in device.shotEvents {
                let m = event.metrics
                let summary = ShotSummary(
                    id: m.shotId.map { String($0) } ?? UUID().uuidString,
                    time: event.wallClockImpactAt,
                    type: m.shotType == .practice ? "Oefenswing" : "Slag",
                    clubSpeed: m.clubMetrics?.clubHeadSpeed.map { Double($0) },
                    ballSpeed: m.ballMetrics?.ballSpeed.map { Double($0) },
                    launchAngle: m.ballMetrics?.launchAngle.map { Double($0) },
                    launchDirection: m.ballMetrics?.launchDirection.map { Double($0) },
                    spin: m.ballMetrics?.totalSpin.map { Double($0) },
                    spinSource: m.ballMetrics?.spinCalcType?.displayName
                )
                self.shots.insert(summary, at: 0)
                self.shots = Array(self.shots.prefix(50))
            }
        })
        tasks.append(Task {
            for await value in connection.batteryUpdates { self.battery = value }
        })
        tasks.append(Task {
            for await info in connection.deviceInfoUpdates { self.deviceInfo = info }
        })
        tasks.append(Task {
            for await issue in device.errors { self.errorText = String(describing: issue.code ?? .unknown) }
        })
        Task { await connection.start() }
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

struct ShotSummary: Identifiable {
    let id: String
    let time: Date
    let type: String
    let clubSpeed: Double?
    let ballSpeed: Double?
    let launchAngle: Double?
    let launchDirection: Double?
    let spin: Double?
    let spinSource: String?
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
                Section("Ontvangen R10-slagen") {
                    if monitor.shots.isEmpty {
                        ContentUnavailableView("Nog geen slagen", systemImage: "figure.golf",
                            description: Text("Zet de Garmin R10 aan en wacht op de verbinding."))
                    } else {
                        ForEach(monitor.shots) { shot in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack { Text(shot.type).bold(); Spacer(); Text(shot.time, style: .time).foregroundStyle(.secondary) }
                                metric("Clubsnelheid", shot.clubSpeed, "m/s")
                                metric("Balsnelheid", shot.ballSpeed, "m/s")
                                metric("Launch angle", shot.launchAngle, "°")
                                metric("Launch direction", shot.launchDirection, "°")
                                metric("Spin", shot.spin, "rpm")
                                if let src = shot.spinSource { Text("Spinbron: \(src)").font(.caption).foregroundStyle(.secondary) }
                            }.padding(.vertical, 4)
                        }
                    }
                }
            }.navigationTitle("Garmin Approach R10")
        }
    }
    @ViewBuilder private func metric(_ name: String, _ value: Double?, _ unit: String) -> some View {
        if let value { LabeledContent(name, value: String(format: "%.1f %@", value, unit)) }
        else { LabeledContent(name, value: "Niet beschikbaar") }
    }
}
