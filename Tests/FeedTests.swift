import XCTest
@testable import MYnews

final class FeedTests: XCTestCase {
    let base = URL(string:"https://example.org/news/feed")!
    func testDiscovery() {
        let html = #"<link href="../rss" rel="alternate" type="application/rss+xml">"#
        XCTAssertEqual(discover(html,base:base).first?.absoluteString,"https://example.org/rss")
        XCTAssertNil(web("javascript:alert(1)",base:base))
        XCTAssertNil(web("https://127.0.0.1/"))
    }
    func testRSS() {
        let xml = "<rss><channel><item><title>A &amp; B</title><description><![CDATA[<p>Report</p>]]></description><link>/article</link><pubDate>Mon, 28 Dec 2026 06:00:00 GMT</pubDate></item></channel></rss>"
        let rows = FeedReader(base).read(Data(xml.utf8))
        XCTAssertEqual(rows.first?.summary,"Report")
        XCTAssertEqual(rows.first?.title,"A & B")
        XCTAssertEqual(rows.first?.id,"https://example.org/article")
        XCTAssertEqual(rows.first?.date,ISO8601DateFormatter().date(from:"2026-12-28T06:00:00Z"))
    }
    func testAtom() {
        let xml = #"<feed><entry><title>Brief</title><link rel="self" href="/self"/><link href="/read"/><updated>2026-10-12T01:02:03.000Z</updated></entry></feed>"#
        let rows = FeedReader(base).read(Data(xml.utf8))
        XCTAssertEqual(rows.first?.id,"https://example.org/read")
        XCTAssertEqual(rows.first?.date,ISO8601DateFormatter().date(from:"2026-10-12T01:02:03Z"))
    }
}
