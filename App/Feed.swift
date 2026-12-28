import Foundation

struct Story: Identifiable, Codable {
    let title: String
    let summary: String
    let url: URL
    let source: URL
    let date: Date
    var id: String { url.absoluteString }
    var paper: String { source.host ?? "News" }
}

enum FeedError: LocalizedError {
    case invalid, unavailable, missing
    var errorDescription: String? {
        switch self {
        case .invalid: return "Enter a public HTTPS website or feed address."
        case .unavailable: return "Could not download this source. Check the address or try again later."
        case .missing: return "No readable feed found. Paste the publisher’s RSS or Atom URL."
        }
    }
}

func web(_ value: String, base: URL? = nil) -> URL? {
    let raw = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "&amp;", with: "&")
    guard !raw.isEmpty, let url = URL(string: raw, relativeTo: base)?.absoluteURL,
          url.scheme?.lowercased() == "https", let host = url.host, host.contains("."),
          url.user == nil, url.password == nil, !host.lowercased().hasSuffix(".local"),
          host.range(of: #"^[\d.]+$"#, options: .regularExpression) == nil else { return nil }
    return url
}

func matches(_ pattern: String, in input: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
    return re.matches(in: input, range: NSRange(input.startIndex..., in: input)).compactMap {
        guard let r = Range($0.range(at: $0.numberOfRanges > 1 ? 1 : 0), in: input) else { return nil }
        return String(input[r])
    }
}

func discover(_ html: String, base: URL) -> [URL] {
    matches(#"<link\b[^>]{1,4096}>"#, in: html).compactMap { tag in
        guard tag.range(of: #"application/(?:rss|atom)\+xml"#, options: [.caseInsensitive,.regularExpression]) != nil,
              let href = matches(#"\shref\s*=\s*["']([^"']+)["']"#, in: tag).first else { return nil }
        return web(href, base: base)
    }
}

func plain(_ input: String) -> String {
    var t = input.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
    for (a,b) in [("&nbsp;"," "),("&quot;","\""),("&#39;","'"),("&apos;","'"),("&amp;","&"),("&lt;","<"),("&gt;",">")] {
        t = t.replacingOccurrences(of: a, with: b)
    }
    return t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in:.whitespacesAndNewlines)
}

final class FeedReader: NSObject, XMLParserDelegate {
    let source: URL
    private var items = [Story]()
    private var fields = [String:String]()
    private var depth = 0
    private var key = ""
    private let iso = ISO8601DateFormatter()
    private let rss = DateFormatter()
    init(_ source: URL) {
        self.source = source
        super.init()
        rss.locale = Locale(identifier:"en_US_POSIX")
        rss.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
    }
    func read(_ data: Data) -> [Story] {
        let parser = XMLParser(data:data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        _ = parser.parse()
        return items
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes attrs: [String:String] = [:]) {
        let tag = elementName.lowercased()
        if depth == 0 {
            if tag == "item" || tag == "entry" { depth = 1; fields = [:] }
            return
        }
        depth += 1
        if depth == 2 {
            key = tag
            if tag == "link", let href = attrs["href"], (attrs["rel"] ?? "alternate") == "alternate" { fields["href"] = href }
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if depth >= 2 && (fields[key]?.utf8.count ?? 0) < 12000 { fields[key,default:""] += string }
    }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        self.parser(parser, foundCharacters:String(decoding:CDATABlock,as:UTF8.self))
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        guard depth > 0 else { return }
        depth -= 1
        guard depth == 0 else { return }
        let title = plain(fields["title"] ?? "")
        let link = fields["href"] ?? fields["link"] ?? fields["guid"] ?? ""
        guard !title.isEmpty, let url = web(link,base:source) else { return }
        let raw = plain(fields["pubdate"] ?? fields["published"] ?? fields["updated"] ?? fields["dc:date"] ?? "")
        let stamp = raw.replacingOccurrences(of: #"\.\d+(?=Z|[+-])"#,with:"",options:.regularExpression)
        let date = iso.date(from:stamp) ?? rss.date(from:raw) ?? Date()
        let summary = plain(fields["description"] ?? fields["summary"] ?? fields["content"] ?? fields["content:encoded"] ?? "")
        items.append(Story(title:title,summary:String(summary.prefix(800)),url:url,source:source,date:date))
        if items.count >= 80 { parser.abortParsing() }
    }
}

enum News {
    static func download(_ url: URL) async throws -> (Data,URL) {
        var request = URLRequest(url:url,timeoutInterval:12)
        request.setValue("MYnews/1.0 (iOS feed reader)",forHTTPHeaderField:"User-Agent")
        let (stream,response) = try await URLSession.shared.bytes(for:request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let final = response.url, web(final.absoluteString) != nil else { throw FeedError.unavailable }
        var data = Data()
        for try await byte in stream {
            data.append(byte)
            if data.count >= 4_000_000 { break }
        }
        return (data,final)
    }
    static func load(_ url: URL, discovery: Bool) async throws -> [Story] {
        let (data,base) = try await download(url)
        let rows = FeedReader(discovery ? base : url).read(data)
        if !rows.isEmpty { return rows }
        if discovery {
            let page = String(decoding:data.prefix(500000),as:UTF8.self)
            for candidate in discover(page,base:base).prefix(3) where candidate != url {
                try Task.checkCancellation()
                if let stories = try? await load(candidate,discovery:false) { return stories }
            }
        }
        throw FeedError.missing
    }
}
