import XCTest
@testable import GNCoursesApp

final class ShotHistoryStoreTests: XCTestCase {
    func testShotHistoryRoundTripsAndCanBeCleared() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GNShotTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ShotHistoryStore(directoryURL: directory)
        let capturedAt = Date(timeIntervalSince1970: 1_798_531_200)
        let shot = ShotRecord(
            id: "test-r10-shot-1",
            deviceShotID: 42,
            capturedAt: capturedAt,
            device: "Garmin Approach R10",
            shotType: "ballStrike",
            clubSpeed: MetricReading(value: 42.5, unit: "m/s", provenance: .measured, sourceDetail: "R10"),
            ballSpeed: MetricReading(value: 61.2, unit: "m/s", provenance: .measured, sourceDetail: "R10"),
            launchAngle: MetricReading(value: 13.4, unit: "deg", provenance: .measured, sourceDetail: "R10"),
            launchDirection: MetricReading(value: -1.2, unit: "deg", provenance: .measured, sourceDetail: "R10"),
            totalSpin: MetricReading(value: 2_450, unit: "rpm", provenance: .derived, sourceDetail: "ratio"),
            spinAxis: MetricReading(value: 4.1, unit: "deg", provenance: .derived, sourceDetail: "ratio")
        )

        try store.save([shot])
        let restored = try store.load()

        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored[0].id, shot.id)
        XCTAssertEqual(restored[0].deviceShotID, shot.deviceShotID)
        XCTAssertEqual(restored[0].capturedAt, shot.capturedAt)
        XCTAssertEqual(restored[0].clubSpeed.value, 42.5)
        XCTAssertEqual(restored[0].ballSpeed.unit, "m/s")
        XCTAssertEqual(restored[0].totalSpin.provenance, .derived)
        XCTAssertEqual(restored[0].spinAxis.sourceDetail, "ratio")

        try store.save([])
        XCTAssertTrue(try store.load().isEmpty)
    }

    func testShotHistoryLoadsEmptyWhenFileIsMissing() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GNShotEmptyTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ShotHistoryStore(directoryURL: directory)

        XCTAssertTrue(try store.load().isEmpty)
    }

    func testNonFiniteMetricIsMarkedUnavailable() {
        let invalid = ShotRecord.reading(Float.nan, unit: "rpm")
        let missing = ShotRecord.reading(nil, unit: "rpm")

        XCTAssertNil(invalid.value)
        XCTAssertEqual(invalid.provenance, .unavailable)
        XCTAssertNil(missing.value)
        XCTAssertEqual(missing.provenance, .unavailable)
    }

    func testSessionHistoryPersistsAndCanBeClosed() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GNSessionTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SessionHistoryStore(directoryURL: directory)
        let started = Date(timeIntervalSince1970: 1_798_531_200)
        var session = GolfSession(id: "session-1", name: "Testtraining", startedAt: started)
        session.shotCount = 3
        session.lastShotAt = started.addingTimeInterval(90)
        session.endedAt = started.addingTimeInterval(120)

        try store.save([session])
        let restored = try store.load()

        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored[0].id, "session-1")
        XCTAssertEqual(restored[0].name, "Testtraining")
        XCTAssertEqual(restored[0].shotCount, 3)
        XCTAssertEqual(restored[0].lastShotAt, session.lastShotAt)
        XCTAssertEqual(restored[0].endedAt, session.endedAt)
        XCTAssertFalse(restored[0].isActive)
    }

    func testOlderShotRecordsDecodeWithoutSessionID() throws {
        let legacyJSON = """
        {
          "id": "legacy-shot",
          "deviceShotID": 7,
          "capturedAt": 1798531200,
          "device": "Garmin Approach R10",
          "shotType": "ballStrike",
          "clubSpeed": {"value": null, "unit": "m/s", "provenance": "unavailable", "sourceDetail": null},
          "ballSpeed": {"value": null, "unit": "m/s", "provenance": "unavailable", "sourceDetail": null},
          "launchAngle": {"value": null, "unit": "deg", "provenance": "unavailable", "sourceDetail": null},
          "launchDirection": {"value": null, "unit": "deg", "provenance": "unavailable", "sourceDetail": null},
          "totalSpin": {"value": null, "unit": "rpm", "provenance": "unavailable", "sourceDetail": null},
          "spinAxis": {"value": null, "unit": "deg", "provenance": "unavailable", "sourceDetail": null}
        }
        """
        let decoded = try JSONDecoder().decode(ShotRecord.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.id, "legacy-shot")
        XCTAssertNil(decoded.sessionID)
    }
    func testSessionAnalysisUsesOnlyLinkedShotsAndCalculatesSummaries() {
        let start = Date(timeIntervalSince1970: 1_798_531_200)
        let session = GolfSession(id: "analysis-session", name: "Analyse", startedAt: start)
        let first = makeShot(id: "first", sessionID: session.id, time: start, clubSpeed: 38, ballSpeed: 55)
        let second = makeShot(id: "second", sessionID: session.id, time: start.addingTimeInterval(30), clubSpeed: 42, ballSpeed: 59)
        let unrelated = makeShot(id: "other", sessionID: "different-session", time: start.addingTimeInterval(10), clubSpeed: 99, ballSpeed: 99)
        let unassigned = makeShot(id: "unassigned", sessionID: nil, time: start.addingTimeInterval(20), clubSpeed: 88, ballSpeed: 88)

        let result = SessionAnalysis(session: session, allShots: [second, unrelated, unassigned, first])

        XCTAssertEqual(result.shots.map(\.id), ["first", "second"])
        XCTAssertEqual(result.clubSpeed.sampleCount, 2)
        XCTAssertEqual(result.clubSpeed.average, 40)
        XCTAssertEqual(result.clubSpeed.minimum, 38)
        XCTAssertEqual(result.clubSpeed.maximum, 42)
        XCTAssertEqual(result.ballSpeed.average, 57)
    }

    private func makeShot(id: String, sessionID: String?, time: Date, clubSpeed: Double, ballSpeed: Double) -> ShotRecord {
        ShotRecord(
            id: id,
            sessionID: sessionID,
            deviceShotID: nil,
            capturedAt: time,
            device: "Garmin Approach R10",
            shotType: "ballStrike",
            clubSpeed: MetricReading(value: clubSpeed, unit: "m/s", provenance: .measured, sourceDetail: "test"),
            ballSpeed: MetricReading(value: ballSpeed, unit: "m/s", provenance: .measured, sourceDetail: "test"),
            launchAngle: .unavailable("deg"),
            launchDirection: .unavailable("deg"),
            totalSpin: .unavailable("rpm"),
            spinAxis: .unavailable("deg")
        )
    }

}
