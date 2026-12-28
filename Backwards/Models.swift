import Foundation
import SwiftUI

enum GameMode: String, CaseIterable, Identifiable, Codable {
    case solo = "Solo", party = "Party", weekly = "Weekly"
    var id: String { rawValue }
}

struct WeeklyChallenge {
    let id: String
    let phrase: String
    static func current(date: Date = Date()) -> Self {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.dateInterval(of: .weekOfYear, for: date)!.start
        let weeks = Int(floor(start.timeIntervalSince(Date(timeIntervalSince1970: 345600)) / 604800))
        let subjects = ["The curious cat", "A tiny robot", "My neighbour", "The sleepy owl", "A dancing penguin", "The last train", "An old guitar", "The purple moon", "A friendly ghost", "The brave mouse", "A paper boat", "The silent radio", "A wandering fox"]
        let endings = ["forgot the words", "took the long way home", "whispered a secret", "ate the moonlight", "found a golden key", "missed the morning bus", "sang at midnight", "wore mismatched socks"]
        let index = ((weeks % (subjects.count * endings.count)) + subjects.count * endings.count) % (subjects.count * endings.count)
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: start)
        return .init(id: String(format: "%04d-W%02d", c.yearForWeekOfYear!, c.weekOfYear!), phrase: subjects[index % subjects.count] + " " + endings[index / subjects.count])
    }
}

struct RoundRecord: Codable, Identifiable {
    let id: UUID
    let date: Date
    let mode: GameMode
    let player: String
    let rating: Int
    let challengeID: String?
}

@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var rounds: [RoundRecord] = []
    @Published var error: String?
    private let root: URL
    private var indexURL: URL { root.appendingPathComponent("rounds.json") }
    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("BackwardsHistory", isDirectory: true)
        do {
            try prepare()
            if FileManager.default.fileExists(atPath: indexURL.path) {
                rounds = try JSONDecoder().decode([RoundRecord].self, from: Data(contentsOf: indexURL))
            }
        } catch { self.error = "Could not read local history. Clear history to reset it." }
    }
    private func prepare() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var url = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
    private func persist(_ list: [RoundRecord]) throws {
        try prepare()
        try JSONEncoder().encode(list).write(to: indexURL, options: [.atomic, .completeFileProtection])
        rounds = list
    }
    func save(_ record: RoundRecord) throws {
        try persist([record] + rounds)
    }
    func delete(_ record: RoundRecord) {
        do { try persist(rounds.filter { $0.id != record.id }); error = nil }
        catch { self.error = "Could not delete the round." }
    }
    func clear() {
        do {
            if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
            rounds = []; error = nil
        } catch { self.error = "Could not clear history." }
    }
}
