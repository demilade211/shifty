import AppKit
import ShiftyCore

/// A photo ready to show beside an answer.
struct PhotoCard: Identifiable, Equatable {
    let id = UUID()
    let image: NSImage
    let caption: String
    let credit: String
    let page: URL?

    static func == (left: PhotoCard, right: PhotoCard) -> Bool { left.id == right.id }
}

/// Fetches photos from Wikipedia, or else Wikimedia Commons. Free and keyless; no cookies, and nothing but the search words is sent.
enum PhotoFinder {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 4
        configuration.httpAdditionalHeaders = ["User-Agent": PhotoSearch.userAgent]
        return URLSession(configuration: configuration)
    }()
    private static let maxBytes = 4_000_000

    /// One photo per request, in order, leaving out any that cannot be found in time.
    static func find(_ requests: [PhotoRequest]) async -> [PhotoCard] {
        await withTaskGroup(of: (Int, PhotoCard?).self) { group in
            for (index, request) in requests.enumerated() {
                group.addTask { (index, await card(for: request)) }
            }
            var cards: [(Int, PhotoCard)] = []
            for await (index, card) in group { if let card { cards.append((index, card)) } }
            return cards.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    private static func card(for request: PhotoRequest) async -> PhotoCard? {
        var found: [FoundPhoto] = []
        if let url = PhotoSearch.wikipediaURL(for: request.search), let (data, _) = try? await session.data(from: url) {
            found = PhotoSearch.parseWikipedia(data)
        }
        if found.isEmpty, let url = PhotoSearch.url(for: request.search), let (data, _) = try? await session.data(from: url) {
            found = PhotoSearch.parse(data)
        }
        for photo in found.prefix(3) {
            guard let (bytes, response) = try? await session.data(from: photo.imageURL),
                  (response as? HTTPURLResponse)?.statusCode == 200, bytes.count <= maxBytes,
                  let image = NSImage(data: bytes) else { continue }
            return PhotoCard(image: image, caption: request.caption, credit: photo.credit, page: photo.pageURL)
        }
        return nil
    }
}
