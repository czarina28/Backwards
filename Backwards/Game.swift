import SwiftUI
import Foundation

@MainActor
final class Game: ObservableObject {
    enum Stage: Int { case original, imitate, compare }
    @Published private(set) var stage: Stage = .original
    @Published var mode: GameMode = .solo
    @Published var playerCount = 2
    @Published private(set) var playerIndex = 0
    @Published private(set) var scores: [Int] = [0, 0]
    @Published private(set) var turns: [Int] = [0, 0]
    @Published var rating = 3
    @Published var error: String?
    @Published private(set) var preparing = false
    @Published private(set) var roundSaved = false
    @Published private(set) var challenge = WeeklyChallenge.current()
    let audio = AudioEngine()
    private var directory: URL?
    private var startTask: Task<Void, Never>?
    private var generation = UUID()

    var playerName: String { mode == .party ? "Player \(playerIndex + 1)" : "You" }
    private func clip(_ name: String) -> URL? { directory?.appendingPathComponent(name + ".caf") }
    private func prepareDirectory() throws {
        if directory != nil { return }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("BackwardsRound-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        directory = root
    }

    func record() {
        if audio.recording { audio.finishRecording(); return }
        guard !preparing, stage != .compare else { return }
        audio.stopPlayback()
        let attempt = stage == .imitate
        do {
            try prepareDirectory()
            guard let url = clip(attempt ? "attempt" : "original") else { throw AudioError.failed }
            try? FileManager.default.removeItem(at: url)
            preparing = true
            let token = generation
            startTask = Task { [weak self] in
                guard let self else { return }
                defer { if self.generation == token { self.preparing = false } }
                do {
                    try await self.audio.start(url: url) { [weak self] result in
                        guard let self, self.generation == token else { return }
                        do {
                            let source = try result.get()
                            guard let reversed = self.clip(attempt ? "result" : "reverse") else { throw AudioError.failed }
                            try? FileManager.default.removeItem(at: reversed)
                            try AudioReverse.file(source, to: reversed)
                            self.stage = attempt ? .compare : .imitate
                        } catch { self.error = error.localizedDescription }
                    }
                } catch is CancellationError {} catch {
                    if self.generation == token { self.error = error.localizedDescription }
                }
            }
        } catch { self.error = error.localizedDescription }
    }

    func play(_ name: String, slow: Bool = false) {
        guard !preparing, !audio.recording, let url = clip(name) else { return }
        do { try audio.play(url, slow: slow) }
        catch { self.error = error.localizedDescription }
    }

    func retry() {
        guard stage == .compare, !roundSaved else { return }
        audio.stopAll()
        for name in ["attempt", "result"] {
            if let url = clip(name) { try? FileManager.default.removeItem(at: url) }
        }
        stage = .imitate
    }

    func finish(history: HistoryStore, save: Bool) {
        guard stage == .compare, !roundSaved else { return }
        if save {
            let record = RoundRecord(id: UUID(), date: Date(), mode: mode, player: playerName, rating: rating, challengeID: mode == .weekly ? challenge.id : nil)
            do { try history.save(record) }
            catch { self.error = "Could not save your history. You can try again or turn off history in Settings."; return }
        }
        if mode == .party { scores[playerIndex] += rating; turns[playerIndex] += 1 }
        roundSaved = true
    }

    func next() {
        if mode == .party && roundSaved { playerIndex = (playerIndex + 1) % playerCount }
        reset()
    }

    func reset() {
        generation = UUID()
        startTask?.cancel(); startTask = nil
        preparing = false
        audio.stopAll()
        if let directory { try? FileManager.default.removeItem(at: directory) }
        directory = nil; stage = .original
        rating = 3; roundSaved = false
        challenge = WeeklyChallenge.current()
    }

    func selectMode(_ mode: GameMode) {
        reset()
        self.mode = mode
        playerIndex = 0
        scores = Array(repeating: 0, count: playerCount)
        turns = Array(repeating: 0, count: playerCount)
    }

    func setPlayers(_ count: Int) {
        playerCount = count
        selectMode(.party)
    }

    func interrupted() {
        if audio.recording || preparing {
            generation = UUID()
            startTask?.cancel(); startTask = nil
            preparing = false
            audio.cancelRecording()
            error = "Recording was interrupted. Please try again."
        }
        audio.stopPlayback()
    }

    static func removeAbandonedRecordings() {
        let root = FileManager.default.temporaryDirectory
        if let files = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            for file in files where file.lastPathComponent.hasPrefix("BackwardsRound-") {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
