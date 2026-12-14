import Combine
import Foundation

/// Usage stats for a single game, persisted in UserDefaults.
struct PlayStats: Codable, Equatable {
    var lastPlayedAt: Date
    var launchCount: Int
    var totalPlaySeconds: TimeInterval
}

/// Tracks when each game was opened and how long it was played, keyed by canonical URL.
@MainActor
final class PlayStatsStore: ObservableObject {

    private static let storageKey = "mlg.playStats"

    static let shared = PlayStatsStore()

    @Published private(set) var stats: [String: PlayStats] = [:]

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    func stats(for urlString: String) -> PlayStats? {
        stats[BookmarkStore.canonicalKey(for: urlString)]
    }

    /// Canonical keys ordered from most to least recently played.
    var recentlyPlayedKeys: [String] {
        stats
            .sorted { $0.value.lastPlayedAt > $1.value.lastPlayedAt }
            .map(\.key)
    }

    var totalLaunches: Int {
        stats.values.reduce(0) { $0 + $1.launchCount }
    }

    var totalPlaySeconds: TimeInterval {
        stats.values.reduce(0) { $0 + $1.totalPlaySeconds }
    }

    /// Formats a duration as "2h 5m" or "12m".
    static func formatDuration(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int(seconds) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
    }

    func recordLaunch(urlString: String, at date: Date = Date()) {
        let key = BookmarkStore.canonicalKey(for: urlString)
        guard !key.isEmpty else { return }
        var entry = stats[key] ?? PlayStats(lastPlayedAt: date, launchCount: 0, totalPlaySeconds: 0)
        entry.lastPlayedAt = date
        entry.launchCount += 1
        stats[key] = entry
        save()
    }

    func recordPlaytime(urlString: String, seconds: TimeInterval) {
        let key = BookmarkStore.canonicalKey(for: urlString)
        guard seconds > 0, var entry = stats[key] else { return }
        entry.totalPlaySeconds += seconds
        stats[key] = entry
        save()
    }

    private func load() {
        guard let data = defaults.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([String: PlayStats].self, from: data) else {
            stats = [:]
            return
        }
        stats = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(stats) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
