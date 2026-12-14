import Combine
import Foundation

/// Persists user-created custom game bookmarks in UserDefaults.
@MainActor
final class BookmarkStore: ObservableObject {

    private static let storageKey = "mlg.customBookmarks"

    static let shared = BookmarkStore()

    @Published private(set) var bookmarks: [GameItem] = []

    private let defaults: UserDefaults

    private static let palette: [(String, String)] = [
        ("4F46E5", "0EA5E9"),
        ("9333EA", "EC4899"),
        ("059669", "0D9488"),
        ("EA580C", "DC2626"),
        ("2563EB", "7C3AED"),
        ("D97706", "16A34A")
    ]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    func isBookmarked(urlString: String) -> Bool {
        bookmark(matching: urlString) != nil
    }

    func bookmark(matching urlString: String) -> GameItem? {
        let key = Self.canonicalKey(for: urlString)
        guard !key.isEmpty else { return nil }
        return bookmarks.first { Self.canonicalKey(for: $0.urlString) == key }
    }

    func addBookmark(title: String, rawURL: String, subtitle: String) {
        let normalizedURL = Self.normalizeURLString(rawURL)
        guard !normalizedURL.isEmpty else { return }

        let resolvedTitle = Self.resolveTitle(title, fallbackURL: normalizedURL)
        let resolvedSubtitle = Self.resolveSubtitle(subtitle)

        // If this URL is already bookmarked, update it in place and move it to the front.
        if let existing = bookmark(matching: normalizedURL) {
            updateBookmark(
                id: existing.id,
                title: resolvedTitle,
                rawURL: normalizedURL,
                subtitle: resolvedSubtitle
            )
            return
        }

        let colors = Self.palette[bookmarks.count % Self.palette.count]

        let item = GameItem(
            title: resolvedTitle,
            urlString: normalizedURL,
            subtitle: resolvedSubtitle,
            symbolName: "bookmark.fill",
            accentHexStart: colors.0,
            accentHexEnd: colors.1,
            isCustom: true
        )

        bookmarks.insert(item, at: 0)
        save()
    }

    func updateBookmark(id: UUID, title: String, rawURL: String, subtitle: String) {
        guard let index = bookmarks.firstIndex(where: { $0.id == id }) else { return }
        let normalizedURL = Self.normalizeURLString(rawURL)
        guard !normalizedURL.isEmpty else { return }

        var item = bookmarks[index]
        item.title = Self.resolveTitle(title, fallbackURL: normalizedURL)
        item.urlString = normalizedURL
        item.subtitle = Self.resolveSubtitle(subtitle)
        bookmarks.remove(at: index)
        bookmarks.insert(item, at: 0)
        save()
    }

    func deleteBookmark(id: UUID) {
        bookmarks.removeAll { $0.id == id }
        save()
    }

    static func normalizeURLString(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.contains("://") {
            return trimmed
        }
        return "https://\(trimmed)"
    }

    static func canonicalKey(for rawURL: String) -> String {
        let normalized = normalizeURLString(rawURL)
        guard let url = URL(string: normalized),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return normalized.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        components.scheme = components.scheme?.lowercased()
        components.host = components.host?.lowercased()
        if components.path == "/" {
            components.path = ""
        } else if components.path.hasSuffix("/") {
            components.path = String(components.path.dropLast())
        }
        return components.string ?? normalized.lowercased()
    }

    private static func resolveTitle(_ title: String, fallbackURL: String) -> String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            return trimmedTitle
        }
        if let host = URL(string: fallbackURL)?.host {
            return host.replacingOccurrences(of: "www.", with: "")
        }
        return fallbackURL
    }

    private static func resolveSubtitle(_ subtitle: String) -> String {
        let trimmed = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Custom URL" : trimmed
    }

    private func load() {
        guard let data = defaults.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([GameItem].self, from: data) else {
            bookmarks = []
            return
        }
        bookmarks = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(bookmarks) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
