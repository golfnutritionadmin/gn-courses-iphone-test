#if canImport(GNExPutt)
import SwiftUI

struct ExPuttScreen: View {
    @EnvironmentObject private var exputt: ExPuttMonitor
    @EnvironmentObject private var monitor: R10Monitor

    var body: some View {
        NavigationStack {
            List {
                Section("ExPutt RG — wifi") {
                    Text("Zet de ExPutt RG in Mobile Mode en verbind hem met hetzelfde wifi-netwerk als de iPad.")
                        .font(.caption).foregroundStyle(.secondary)
                    LabeledContent("Status", value: exputt.status)
                    if let firmware = exputt.firmware {
                        LabeledContent("Firmware", value: firmware)
                    }
                    if !monitor.storageAvailable {
                        Text("Lokale opslag is niet beschikbaar. Apparaatverbindingen zijn geblokkeerd om meetgegevens niet te verliezen.")
                            .font(.caption).foregroundStyle(.red)
                    }
                    TextField("IP-adres (bijv. 192.168.1.40)", text: $exputt.ipAddress)
                        .disabled(!monitor.storageAvailable)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.decimalPad)
                    Toggle(
                        "Linkshandige speler",
                        isOn: Binding(
                            get: { exputt.isLeftHanded },
                            set: { exputt.setHandedness(left: $0) }
                        )
                    )
                    Button {
                        exputt.discoverAndConnect()
                    } label: {
                        Label(exputt.isDiscovering ? "Zoeken…" : "Zoek ExPutt op wifi", systemImage: "wifi")
                    }
                    .disabled(exputt.isDiscovering || !monitor.storageAvailable)
                    Button {
                        exputt.findMat()
                    } label: {
                        Label("Mat opnieuw zoeken", systemImage: "viewfinder")
                    }
                    .disabled(!exputt.isReady || !monitor.storageAvailable)
                    Button {
                        exputt.connectManually()
                    } label: {
                        Label("Verbind met IP-adres", systemImage: "link")
                    }
                    .disabled(!monitor.storageAvailable)
                    Button(role: .destructive) {
                        exputt.stop()
                    } label: {
                        Label("Verbinding verbreken", systemImage: "xmark.circle")
                    }
                    if let error = exputt.errorText {
                        Text(error).foregroundStyle(.red)
                    }
                    if let error = monitor.errorText {
                        Text(error).foregroundStyle(.red)
                    }
                    if let error = monitor.sessionError {
                        Text(error).foregroundStyle(.red)
                    }
                    if let eventType = exputt.lastEventType {
                        LabeledContent("Laatste protocolbericht", value: eventType)
                    }
                    if let unknown = exputt.lastUnknownEvent, !unknown.isEmpty {
                        Text("Onbekend bericht: \(unknown)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let lastEvent = exputt.lastEventAt {
                        LabeledContent("Laatste apparaatbericht", value: lastEvent.formatted(date: .omitted, time: .standard))
                    }
                }

                Section("Laatste putt") {
                    if let putt = exputt.latestPutt {
                        LabeledContent("Balsnelheid", value: metric(putt.ballSpeed))
                        LabeledContent("Start richting", value: metric(putt.launchDirection))
                        LabeledContent("Putterpad", value: metric(putt.putterPath))
                        LabeledContent("Slagvlak", value: metric(putt.faceAngle))
                        LabeledContent("Putter snelheid", value: metric(putt.putterSpeed))
                        Text("Putter snelheid is niet bevestigd als betrouwbare ExPutt-meetwaarde.")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Spin en verticale lancering worden niet door de ExPutt RG gemeten.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        ContentUnavailableView(
                            "Nog geen putt ontvangen",
                            systemImage: "figure.golf",
                            description: Text("Verbind de ExPutt RG en plaats de bal op de mat.")
                        )
                    }
                }

                Section("Lokaal opgeslagen putts") {
                    if monitor.putts.isEmpty {
                        Text("Nog geen opgeslagen putts.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(monitor.putts.prefix(30)) { putt in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(putt.receivedAt, style: .date)
                                    Spacer()
                                    Text(putt.capturedAt, style: .time)
                                        .foregroundStyle(.secondary)
                                }
                                Text("\(metric(putt.ballSpeed)) · richting \(metric(putt.launchDirection))")
                                    .font(.subheadline)
                                if putt.sessionID != nil {
                                    Text("Onderdeel van trainingssessie")
                                        .font(.caption).foregroundStyle(.secondary)
                                } else {
                                    Text("Buiten een trainingssessie")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
            .navigationTitle("ExPutt RG")
        }
    }

    private func metric(_ reading: MetricReading) -> String {
        guard let value = reading.value else { return "Niet gemeten" }
        return String(format: "%.2f %@", value, reading.unit)
    }
}

#endif
