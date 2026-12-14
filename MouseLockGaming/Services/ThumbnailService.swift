import CryptoKit
import Foundation
import UIKit

enum ThumbnailStyle {
    /// Wide promotional image from og:image or twitter:image.
    case banner
    /// High-resolution square favicon fallback.
    case favicon
}

struct ThumbnailResult {
    let image: UIImage
    let style: ThumbnailStyle
}

/// Asynchronously fetches site thumbnails (og:image / twitter:image -> Google high-res favicon),
/// caches them in memory and on disk under Caches/, and deduplicates concurrent requests.
actor ThumbnailService {

    static let shared = ThumbnailService()

    private let memoryCache = NSCache<NSString, CachedEntry>()
    private let session: URLSession
    private let cacheDirectory: URL
    private var inFlightTasks: [String: Task<ThumbnailResult?, Never>] = [:]

    private final class CachedEntry: NSObject {
        let image: UIImage
        let style: ThumbnailStyle

        init(image: UIImage, style: ThumbnailStyle) {
            self.image = image
            self.style = style
        }
    }

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.httpAdditionalHeaders = [
            "User-Agent": PointerLockBridge.desktopUserAgent,
            "Accept": "text/html,application/xhtml+xml,image/webp,image/png,image/jpeg,*/*;q=0.8"
        ]
        self.session = URLSession(configuration: config)

        let cachesBase = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = cachesBase.appendingPathComponent("MouseLockGamingThumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheDirectory = dir

        memoryCache.countLimit = 80
    }

    func thumbnail(for urlString: String) async -> ThumbnailResult? {
        let key = cacheKey(for: urlString)

        if let cached = memoryCache.object(forKey: key as NSString) {
            return ThumbnailResult(image: cached.image, style: cached.style)
        }

        if let diskResult = loadFromDisk(key: key) {
            memoryCache.setObject(
                CachedEntry(image: diskResult.image, style: diskResult.style),
                forKey: key as NSString
            )
            return diskResult
        }

        if let existingTask = inFlightTasks[key] {
            return await existingTask.value
        }

        let task = Task<ThumbnailResult?, Never> { [weak self] in
            guard let self else { return nil }
            let result = await self.fetchRemoteThumbnail(for: urlString)
            if let result {
                await self.store(result, forKey: key)
            }
            return result
        }

        inFlightTasks[key] = task
        let result = await task.value
        inFlightTasks.removeValue(forKey: key)
        return result
    }

    func clearCache() {
        memoryCache.removeAllObjects()
        try? FileManager.default.removeItem(at: cacheDirectory)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Remote Fetch Pipeline

    private func fetchRemoteThumbnail(for urlString: String) async -> ThumbnailResult? {
        guard let pageURL = URL(string: urlString),
              let scheme = pageURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }

        // 1. Attempt to fetch HTML and extract og:image / twitter:image
        if let metaImageURL = await fetchMetaImageURL(from: pageURL),
           let image = await downloadImage(from: metaImageURL) {
            let aspect = image.size.width / max(image.size.height, 1)
            let style: ThumbnailStyle = (aspect >= 1.15 || image.size.width >= 300) ? .banner : .favicon
            return ThumbnailResult(image: image, style: style)
        }

        // 2. Fallback to Google's high-resolution favicon API
        if let host = pageURL.host,
           let encodedHost = host.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let faviconURL = URL(string: "https://www.google.com/s2/favicons?domain=\(encodedHost)&sz=256"),
           let favicon = await downloadImage(from: faviconURL) {
            return ThumbnailResult(image: favicon, style: .favicon)
        }

        return nil
    }

    private func fetchMetaImageURL(from pageURL: URL) async -> URL? {
        var request = URLRequest(url: pageURL)
        request.timeoutInterval = 7

        guard let (data, response) = try? await session.data(for: request),
              let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            return nil
        }

        // Only inspect the first 128KB where <head> meta tags live
        let headSlice = data.prefix(131_072)
        guard let html = String(data: headSlice, encoding: .utf8)
            ?? String(data: headSlice, encoding: .isoLatin1) else {
            return nil
        }

        guard let rawImageURL = Self.extractMetaImageURL(from: html) else {
            return nil
        }

        let unescaped = rawImageURL
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if unescaped.hasPrefix("//") {
            return URL(string: "\(pageURL.scheme ?? "https"):\(unescaped)")
        }
        return URL(string: unescaped, relativeTo: pageURL)?.absoluteURL
    }

    private func downloadImage(from url: URL) async -> UIImage? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 7

        guard let (data, response) = try? await session.data(for: request),
              let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode),
              let image = UIImage(data: data),
              image.size.width >= 16,
              image.size.height >= 16 else {
            return nil
        }
        return image
    }

    // MARK: - HTML Meta Tag Parsing

    private static let metaTagRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"<meta\b[^>]*>"#,
        options: [.caseInsensitive]
    )

    private static let attributeRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))"#,
        options: [.caseInsensitive]
    )

    private static func extractMetaImageURL(from html: String) -> String? {
        guard let metaRegex = metaTagRegex, let attrRegex = attributeRegex else {
            return nil
        }

        let fullRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let matches = metaRegex.matches(in: html, range: fullRange)

        var twitterCandidate: String?

        for match in matches {
            guard let tagRange = Range(match.range, in: html) else { continue }
            let tag = String(html[tagRange])
            let tagNSRange = NSRange(tag.startIndex..<tag.endIndex, in: tag)

            var attributes: [String: String] = [:]
            for attrMatch in attrRegex.matches(in: tag, range: tagNSRange) {
                guard let nameRange = Range(attrMatch.range(at: 1), in: tag) else { continue }
                let attrName = tag[nameRange].lowercased()

                let valueRange = [2, 3, 4]
                    .compactMap { Range(attrMatch.range(at: $0), in: tag) }
                    .first
                if let valueRange {
                    attributes[attrName] = String(tag[valueRange])
                }
            }

            let key = (attributes["property"] ?? attributes["name"] ?? "").lowercased()
            guard let content = attributes["content"], !content.isEmpty else { continue }

            if key == "og:image" || key == "og:image:secure_url" {
                return content
            }
            if twitterCandidate == nil && (key == "twitter:image" || key == "twitter:image:src") {
                twitterCandidate = content
            }
        }

        return twitterCandidate
    }

    // MARK: - Disk & Memory Caching

    private func cacheKey(for urlString: String) -> String {
        let digest = SHA256.hash(data: Data(urlString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func diskURL(for key: String, style: ThumbnailStyle) -> URL {
        let suffix = style == .banner ? "_banner.bin" : "_favicon.bin"
        return cacheDirectory.appendingPathComponent(key + suffix)
    }

    private func loadFromDisk(key: String) -> ThumbnailResult? {
        let bannerURL = diskURL(for: key, style: .banner)
        if let data = try? Data(contentsOf: bannerURL), let image = UIImage(data: data) {
            return ThumbnailResult(image: image, style: .banner)
        }
        let faviconURL = diskURL(for: key, style: .favicon)
        if let data = try? Data(contentsOf: faviconURL), let image = UIImage(data: data) {
            return ThumbnailResult(image: image, style: .favicon)
        }
        return nil
    }

    private func store(_ result: ThumbnailResult, forKey key: String) {
        memoryCache.setObject(
            CachedEntry(image: result.image, style: result.style),
            forKey: key as NSString
        )

        let targetURL = diskURL(for: key, style: result.style)
        let data = result.style == .banner
            ? (result.image.jpegData(compressionQuality: 0.85) ?? result.image.pngData())
            : result.image.pngData()

        if let data {
            try? data.write(to: targetURL, options: .atomic)
        }
    }
}
