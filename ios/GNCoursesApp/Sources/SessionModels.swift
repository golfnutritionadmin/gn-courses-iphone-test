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
