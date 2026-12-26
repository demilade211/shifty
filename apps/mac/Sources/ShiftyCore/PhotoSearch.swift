import Foundation

/// A photo the model wants beside its answer: general search words and a short caption.
public struct PhotoRequest: Decodable, Equatable, Sendable {
    public let search: String, caption: String

    public init(search: String, caption: String) {
        self.search = search
        self.caption = caption
    }

    public static let maxPhotos = 2

    /// At most two, with short general searches. Anything that looks like personal details never leaves the Mac.
    static func clean(_ raw: [PhotoRequest]) -> [PhotoRequest] {
        raw.compactMap { photo -> PhotoRequest? in
            let search = photo.search.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !search.isEmpty, search.count <= 60, !PhotoSearch.looksPersonal(search) else { return nil }
            let caption = String(photo.caption.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
            return PhotoRequest(search: search, caption: caption.isEmpty ? search : caption)
        }
        .prefix(maxPhotos).map { $0 }
    }
}

/// A photo found on Wikimedia Commons, with the credit its licence asks for.
public struct FoundPhoto: Equatable, Sendable {
    public let imageURL: URL, pageURL: URL?, credit: String
}

/// Free photos from Wikipedia and Wikimedia Commons: no key, no cost, and only freely licensed pictures.
/// Wikipedia comes first: its search finds the article for a thing and that article's main photo. Commons, a
/// search of the photos themselves, is the fallback; its search is often too busy to answer.
public enum PhotoSearch {
    public static let userAgent = "Shifty/0.1 (macOS desktop assistant)"

    static func looksPersonal(_ text: String) -> Bool {
        text.contains("@") || text.range(of: #"\d{6,}"#, options: .regularExpression) != nil
            || text.range(of: #"(?i)\b(my|me|mine|our)\b"#, options: .regularExpression) != nil
    }

    public static func wikipediaURL(for search: String, width: Int = 640) -> URL? {
        var parts = URLComponents(string: "https://en.wikipedia.org/w/api.php")
        parts?.queryItems = [
            .init(name: "action", value: "query"), .init(name: "format", value: "json"), .init(name: "formatversion", value: "2"),
            .init(name: "generator", value: "search"), .init(name: "gsrsearch", value: search), .init(name: "gsrlimit", value: "4"),
            .init(name: "prop", value: "pageimages|info"), .init(name: "piprop", value: "thumbnail"), .init(name: "pithumbsize", value: String(width)),
            .init(name: "pilicense", value: "free"), .init(name: "inprop", value: "url"),
        ]
        return parts?.url
    }

    private struct Articles: Decodable {
        struct Query: Decodable { let pages: [Page] }
        struct Page: Decodable {
            struct Thumbnail: Decodable { let source: String }
            let index: Int?, title: String, thumbnail: Thumbnail?, fullurl: String?
        }
        let query: Query?
    }

    /// The main photo of each article found, best match first.
    public static func parseWikipedia(_ data: Data) -> [FoundPhoto] {
        guard let pages = (try? JSONDecoder().decode(Articles.self, from: data))?.query?.pages else { return [] }
        return pages.sorted { ($0.index ?? .max) < ($1.index ?? .max) }.compactMap { page in
            guard let source = page.thumbnail?.source, let url = URL(string: source), url.scheme == "https",
                  !url.path.lowercased().hasSuffix(".svg.png") else { return nil } // drawings and logos are not photos
            return FoundPhoto(imageURL: url, pageURL: page.fullurl.flatMap(URL.init(string:)), credit: "Wikipedia: " + String(page.title.prefix(40)))
        }
    }

    public static func url(for search: String, width: Int = 640) -> URL? {
        var parts = URLComponents(string: "https://commons.wikimedia.org/w/api.php")
        parts?.queryItems = [
            .init(name: "action", value: "query"), .init(name: "format", value: "json"), .init(name: "formatversion", value: "2"),
            .init(name: "generator", value: "search"), .init(name: "gsrsearch", value: search + " filetype:bitmap"),
            .init(name: "gsrnamespace", value: "6"), .init(name: "gsrlimit", value: "6"),
            .init(name: "prop", value: "imageinfo"), .init(name: "iiprop", value: "url|mime|extmetadata"),
            .init(name: "iiextmetadatafilter", value: "Artist|LicenseShortName"), .init(name: "iiurlwidth", value: String(width)),
        ]
        return parts?.url
    }

    private struct Response: Decodable {
        struct Query: Decodable { let pages: [Page] }
        struct Page: Decodable { let index: Int?, imageinfo: [Info]? }
        struct Info: Decodable {
            let thumburl: String?, descriptionurl: String?, mime: String?
            let extmetadata: [String: Value]?
        }
        struct Value: Decodable { let value: String? }
        let query: Query?
    }

    /// The best match first: search order, photos only (no drawings, PDFs or videos).
    public static func parse(_ data: Data) -> [FoundPhoto] {
        guard let pages = (try? JSONDecoder().decode(Response.self, from: data))?.query?.pages else { return [] }
        return pages.sorted { ($0.index ?? .max) < ($1.index ?? .max) }.compactMap { page in
            guard let info = page.imageinfo?.first, ["image/jpeg", "image/png", "image/webp"].contains(info.mime ?? ""),
                  let thumb = info.thumburl, let url = URL(string: thumb), url.scheme == "https" else { return nil }
            let artist = plain(info.extmetadata?["Artist"]?.value ?? "")
            let licence = plain(info.extmetadata?["LicenseShortName"]?.value ?? "")
            let credit = [artist.isEmpty ? nil : String(artist.prefix(40)), licence.isEmpty ? nil : licence].compactMap { $0 }.joined(separator: ", ")
            return FoundPhoto(imageURL: url, pageURL: info.descriptionurl.flatMap(URL.init(string:)), credit: credit.isEmpty ? "Wikimedia Commons" : credit)
        }
    }

    /// Commons credits are HTML, such as a link around the photographer's name.
    static func plain(_ html: String) -> String {
        html.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}
