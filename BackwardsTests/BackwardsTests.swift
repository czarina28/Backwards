import XCTest
import AVFoundation
@testable import Backwards

final class BackwardsTests: XCTestCase {
    func testReverseFrames() {
        XCTAssertEqual(AudioReverse.reverseFrames([1, 2, 3], channels: 1), [3, 2, 1])
        XCTAssertEqual(AudioReverse.reverseFrames([1, 10, 2, 20, 3, 30], channels: 2), [3, 30, 2, 20, 1, 10])
        XCTAssertEqual(AudioReverse.reverseFrames([Int](), channels: 1), [])
    }

    func testActualPCMReversalPreservesChannels() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.caf")
        let destination = directory.appendingPathComponent("destination.caf")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
        buffer.frameLength = 4
        let channels = try XCTUnwrap(buffer.floatChannelData)
        for i in 0..<4 {
            channels[0][i] = Float(i) / 10
            channels[1][i] = Float(i + 4) / 10
        }
        do {
            let file = try AVAudioFile(forWriting: source, settings: format.settings)
            try file.write(from: buffer)
        }
        try AudioReverse.file(source, to: destination)
        let file = try AVAudioFile(forReading: destination)
        let output = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4))
        try file.read(into: output)
        XCTAssertEqual(output.frameLength, 4)
        let data = try XCTUnwrap(output.floatChannelData)
        for i in 0..<4 {
            XCTAssertEqual(data[0][i], Float(3-i)/10, accuracy: 0.0001)
            XCTAssertEqual(data[1][i], Float(7-i)/10, accuracy: 0.0001)
        }
    }

    func testWeeklyChallengeChangesAtMondayUTC() {
        let f = ISO8601DateFormatter()
        let sunday = f.date(from: "2026-12-27T23:59:59Z")!
        let monday = f.date(from: "2026-12-28T00:00:00Z")!
        XCTAssertNotEqual(WeeklyChallenge.current(date: sunday).id, WeeklyChallenge.current(date: monday).id)
        XCTAssertNotEqual(WeeklyChallenge.current(date: sunday).phrase, WeeklyChallenge.current(date: monday).phrase)
        XCTAssertEqual(WeeklyChallenge.current(date: monday).phrase, WeeklyChallenge.current(date: monday.addingTimeInterval(3600)).phrase)
    }

    @MainActor func testHistoryPersistenceAndDeletion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HistoryStore(root: root)
        let record = RoundRecord(id: UUID(), date: Date(), mode: .solo, player: "You", rating: 4, challengeID: nil)
        try store.save(record)
        let restored = HistoryStore(root: root)
        XCTAssertEqual(restored.rounds.first?.id, record.id)
        restored.delete(record)
        XCTAssertTrue(HistoryStore(root: root).rounds.isEmpty)
        restored.clear()
        XCTAssertTrue(restored.rounds.isEmpty)
    }

    @MainActor func testPartyReset() {
        let game = Game()
        game.setPlayers(4)
        XCTAssertEqual(game.scores, [0, 0, 0, 0])
        XCTAssertEqual(game.playerName, "Player 1")
        game.selectMode(.solo)
        XCTAssertEqual(game.playerName, "You")
        XCTAssertEqual(game.stage, .original)
    }
}
