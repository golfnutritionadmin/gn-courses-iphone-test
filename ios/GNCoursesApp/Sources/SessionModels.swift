import Foundation

struct GolfSession: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    let startedAt: Date
    var endedAt: Date?
    var shotCount: Int
    var lastShotAt: Date?

    var isActive: Bool { endedAt == nil }

    init(id: String = UUID().uuidString, name: String, startedAt: Date = Date(),
         endedAt: Date? = nil, shotCount: Int = 0, lastShotAt: Date? = nil) {
        self.id = id
        self.name = name
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.shotCount = shotCount
        self.lastShotAt = lastShotAt
    }
}

struct SessionHistoryStore {
    private let fileName = "GNGolfSessions-v1.json"
    private let directoryURL: URL

    init(directoryURL: URL? = nil) {
        self.directoryURL = directoryURL ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var fileURL: URL { directoryURL.appendingPathComponent(fileName) }

    func load() throws -> [GolfSession] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([GolfSession].self, from: data)
    }

    func save(_ sessions: [GolfSession]) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(sessions)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
}


/// A measured ExPutt RG putt. Unidentified device fields are preserved in rawValues
/// but are not presented as known golf metrics.
struct PuttRecord: Identifiable, Codable {
    let id: String
    var sessionID: String?
    let receivedAt: Date
    let device: String
    let launchDirection: MetricReading
    let ballSpeed: MetricReading
    let putterSpeed: MetricReading
    let putterPath: MetricReading
    let faceAngle: MetricReading
    let verticalLaunch: MetricReading
    let totalSpin: MetricReading
    let rawValues: [Double?]

    init(
        id: String = UUID().uuidString,
        sessionID: String? = nil,
        receivedAt: Date = Date(),
        launchDirectionDeg: Double,
        ballSpeedMps: Double,
        putterSpeedMpsUnconfirmed: Double?,
        putterPathDeg: Double?,
        faceAngleDeg: Double?,
        rawValues: [Double?]
    ) {
        self.id = id
        self.sessionID = sessionID
        self.receivedAt = receivedAt
        self.device = "ExPutt RG"
        self.launchDirection = Self.reading(launchDirectionDeg, unit: "deg", detail: "ExPutt RG")
        self.ballSpeed = Self.reading(ballSpeedMps, unit: "m/s", detail: "ExPutt RG")
        self.putterSpeed = Self.reading(
            putterSpeedMpsUnconfirmed,
            unit: "m/s",
            provenance: .unconfirmed,
            detail: "ExPutt veld 4; betekenis niet bevestigd"
        )
        self.putterPath = Self.reading(putterPathDeg, unit: "deg", detail: "ExPutt RG")
        self.faceAngle = Self.reading(faceAngleDeg, unit: "deg", detail: "ExPutt RG")
        self.verticalLaunch = .unavailable("deg")
        self.totalSpin = .unavailable("rpm")
        self.rawValues = rawValues.map { value in
            guard let value, value.isFinite else { return nil }
            return value
        }
    }

    private static func reading(
        _ value: Double?,
        unit: String,
        provenance: MeasurementProvenance = .measured,
        detail: String
    ) -> MetricReading {
        guard let value, value.isFinite else { return .unavailable(unit) }
        return MetricReading(value: value, unit: unit, provenance: provenance, sourceDetail: detail)
    }
}
