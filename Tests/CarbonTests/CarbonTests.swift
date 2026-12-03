import XCTest
@testable import CarbonApp

final class CarbonTests: XCTestCase {
    func testFilesAreNamedLikeApples() {
        let date = Date(timeIntervalSince1970: 1_796_190_000) // 2026-12-02 05:40:00 UTC
        let utc = TimeZone(identifier: "UTC")!
        XCTAssertEqual(ScreenshotPreferences.fileName(base: "Screenshot", date: date, timeZone: utc), "Screenshot 2026-12-02 at 5.40.00 AM")
        XCTAssertEqual(ScreenshotPreferences.fileName(base: "Shot", date: nil), "Shot")
    }

    @MainActor
    func testThumbnailsFitAndAreNeverSlivers() {
        XCTAssertEqual(ThumbnailPanel.size(for: NSSize(width: 100, height: 80)), NSSize(width: 100, height: 80))
        XCTAssertEqual(ThumbnailPanel.size(for: NSSize(width: 2200, height: 1000)), NSSize(width: 220, height: 100))
        XCTAssertEqual(ThumbnailPanel.size(for: NSSize(width: 900, height: 1800)), NSSize(width: 75, height: 150))
        XCTAssertEqual(ThumbnailPanel.size(for: NSSize(width: 3000, height: 8)), NSSize(width: 220, height: 24))
        XCTAssertEqual(ThumbnailPanel.size(for: NSSize(width: 6, height: 2400)), NSSize(width: 24, height: 150))
    }
}
