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
    func testSQLitePersistsShotsSessionsAndKeepsLatest500() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GNBridgeSQLiteTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try LocalGolfDatabase(directoryURL: directory)
        let started = Date(timeIntervalSince1970: 1_798_531_200)
        let importedShots = (0...500).map { index in
            ShotRecord(
                id: "sqlite-shot-\(index)",
                deviceShotID: UInt32(index),
                capturedAt: started.addingTimeInterval(Double(index)),
                device: "Garmin Approach R10",
                shotType: "ballStrike",
                clubSpeed: .unavailable("m/s"),
                ballSpeed: .unavailable("m/s"),
                launchAngle: .unavailable("deg"),
                launchDirection: .unavailable("deg"),
                totalSpin: .unavailable("rpm"),
                spinAxis: .unavailable("deg")
            )
        }
        try database.saveShots(importedShots)

        let session = GolfSession(id: "sqlite-session", name: "SQLite test", startedAt: started)
        let latestShot = ShotRecord(
            id: "sqlite-shot-501",
            sessionID: session.id,
            deviceShotID: 501,
            capturedAt: started.addingTimeInterval(501),
            device: "Garmin Approach R10",
            shotType: "ballStrike",
            clubSpeed: .unavailable("m/s"),
            ballSpeed: .unavailable("m/s"),
            launchAngle: .unavailable("deg"),
            launchDirection: .unavailable("deg"),
            totalSpin: .unavailable("rpm"),
            spinAxis: .unavailable("deg")
        )
        let updatedSession = GolfSession(
            id: session.id,
            name: session.name,
            startedAt: started,
            shotCount: 1,
            lastShotAt: latestShot.capturedAt
        )
        try database.recordShot(latestShot, updatedSession: updatedSession)

        let restoredShots = try database.loadShots()
        XCTAssertEqual(restoredShots.count, 500)
        XCTAssertEqual(restoredShots.first?.id, "sqlite-shot-501")
        XCTAssertFalse(restoredShots.contains(where: { $0.id == "sqlite-shot-0" }))
        XCTAssertFalse(restoredShots.contains(where: { $0.id == "sqlite-shot-1" }))

        let restoredSessions = try database.loadSessions()
        XCTAssertEqual(restoredSessions.count, 1)
        XCTAssertEqual(restoredSessions[0].id, session.id)
        XCTAssertEqual(restoredSessions[0].shotCount, 1)
        XCTAssertEqual(restoredSessions[0].lastShotAt, latestShot.capturedAt)
    }

    func testPuttRecordPreservesRawDataAndMarksUnknownMetricsUnavailable() {
        let putt = PuttRecord(
            launchDirectionDeg: 1.25,
            ballSpeedMps: 2.4,
            putterSpeedMpsUnconfirmed: 1.5,
            putterPathDeg: -0.8,
            faceAngleDeg: 0.4,
            rawValues: Array(repeating: 1.0, count: 16)
        )

        XCTAssertEqual(putt.launchDirection.value, 1.25)
        XCTAssertEqual(putt.ballSpeed.value, 2.4)
        XCTAssertEqual(putt.putterSpeed.provenance, .unconfirmed)
        XCTAssertEqual(putt.putterPath.value, -0.8)
        XCTAssertEqual(putt.faceAngle.value, 0.4)
        XCTAssertEqual(putt.verticalLaunch.provenance, .unavailable)
        XCTAssertEqual(putt.totalSpin.provenance, .unavailable)
        XCTAssertEqual(putt.rawValues.count, 16)
    }

    func testSQLitePersistsPuttAndUpdatesSessionInSameStore() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GNBridgePuttSQLite-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try LocalGolfDatabase(directoryURL: directory)
        let started = Date(timeIntervalSince1970: 1_798_531_200)
        let session = GolfSession(id: "putt-session", name: "Putting", startedAt: started, shotCount: 1)
        let putt = PuttRecord(
            sessionID: session.id,
            receivedAt: started.addingTimeInterval(30),
            launchDirectionDeg: -0.5,
            ballSpeedMps: 2.1,
            putterSpeedMpsUnconfirmed: nil,
            putterPathDeg: nil,
            faceAngleDeg: nil,
            rawValues: Array(repeating: -9999, count: 16)
        )
        let updated = GolfSession(
            id: session.id,
            name: session.name,
            startedAt: started,
            shotCount: 2,
            lastShotAt: putt.receivedAt
        )

        try database.recordPutt(putt, updatedSession: updated)

        let restored = try database.loadPutts()
        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored[0].id, putt.id)
        XCTAssertEqual(restored[0].sessionID, session.id)
        XCTAssertEqual(restored[0].rawValues.count, 16)
        XCTAssertNil(restored[0].putterSpeed.value)
        let restoredSession = try XCTUnwrap(database.loadSessions().first)
        XCTAssertEqual(restoredSession.shotCount, 2)
        XCTAssertEqual(restoredSession.lastShotAt, putt.receivedAt)
    }

    func testSQLiteBulkImportPreservesLegacyShotsAndSessions() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GNBridgeMigrationTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = try LocalGolfDatabase(directoryURL: directory)
        let started = Date(timeIntervalSince1970: 1_798_531_200)
        let shot = ShotRecord(
            id: "legacy-import-shot",
            sessionID: "legacy-import-session",
            deviceShotID: 9,
            capturedAt: started,
            device: "Garmin Approach R10",
            shotType: "ballStrike",
            clubSpeed: .unavailable("m/s"),
            ballSpeed: .unavailable("m/s"),
            launchAngle: .unavailable("deg"),
            launchDirection: .unavailable("deg"),
            totalSpin: .unavailable("rpm"),
            spinAxis: .unavailable("deg")
        )
        let session = GolfSession(
            id: "legacy-import-session",
            name: "Imported session",
            startedAt: started,
            shotCount: 1,
            lastShotAt: started
        )

        try database.saveShots([shot])
        try database.saveSessions([session])

        XCTAssertEqual(try database.loadShots().map(\.id), [shot.id])
        XCTAssertEqual(try database.loadSessions().map(\.id), [session.id])
    }


}
