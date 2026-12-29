import Foundation

struct ShotMetricSummary: Equatable {
    let sampleCount: Int
    let average: Double?
    let minimum: Double?
    let maximum: Double?

    init(readings: [MetricReading]) {
        let values = readings.compactMap(\.value).filter(\.isFinite)
        sampleCount = values.count
        guard !values.isEmpty else {
            average = nil
            minimum = nil
            maximum = nil
            return
        }
        average = values.reduce(0, +) / Double(values.count)
        minimum = values.min()
        maximum = values.max()
    }
}

struct SessionAnalysis {
    let session: GolfSession
    let shots: [ShotRecord]
    let clubSpeed: ShotMetricSummary
    let ballSpeed: ShotMetricSummary
    let launchAngle: ShotMetricSummary
    let totalSpin: ShotMetricSummary

    init(session: GolfSession, allShots: [ShotRecord]) {
        self.session = session
        let matchingShots = allShots
            .filter { $0.sessionID == session.id }
            .sorted { $0.capturedAt < $1.capturedAt }
        shots = matchingShots
        clubSpeed = ShotMetricSummary(readings: matchingShots.map(\.clubSpeed))
        ballSpeed = ShotMetricSummary(readings: matchingShots.map(\.ballSpeed))
        launchAngle = ShotMetricSummary(readings: matchingShots.map(\.launchAngle))
        totalSpin = ShotMetricSummary(readings: matchingShots.map(\.totalSpin))
    }

    var duration: TimeInterval {
        max(0, (session.endedAt ?? session.lastShotAt ?? session.startedAt)
            .timeIntervalSince(session.startedAt))
    }
}
