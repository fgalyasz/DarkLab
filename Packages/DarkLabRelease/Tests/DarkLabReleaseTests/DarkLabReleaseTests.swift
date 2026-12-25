import XCTest
@testable import DarkLabRelease

private struct MockFetcher: ReleaseDataFetching {
    let result: Result<Data, Error>
    func fetch(url: URL) async throws -> Data {
        try result.get()
    }
}

final class DarkLabReleaseTests: XCTestCase {
    func testSemVerOrdering() {
        XCTAssertTrue(SemVer("2.0.0")! > SemVer("1.0.33")!)
        XCTAssertTrue(SemVer("v2.1.0")! > SemVer("2.0.9")!)
        XCTAssertFalse(SemVer("2.0.0")! > SemVer("2.0.0")!)
        XCTAssertNil(SemVer("invalid"))
        XCTAssertNil(SemVer("1.2"))
    }

    func testUpdateCheckerValidAndMissingAssets() async throws {
        let json = """
        {
          "tag_name": "v2.1.0",
          "body": "Faster AI Super-Res",
          "assets": [
            {"name": "DarkLab.dmg", "browser_download_url": "https://example.com/DarkLab.dmg"}
          ]
        }
        """
        let info = try await UpdateChecker.fetchLatest(fetcher: MockFetcher(result: .success(Data(json.utf8))))
        XCTAssertEqual(info.version, "2.1.0")
        XCTAssertTrue(UpdateChecker.shouldOfferUpdate(current: "2.0.0", latest: info, skipped: ""))
        XCTAssertFalse(UpdateChecker.shouldOfferUpdate(current: "2.0.0", latest: info, skipped: "2.1.0"))
        XCTAssertFalse(UpdateChecker.shouldOfferUpdate(current: "2.1.0", latest: info, skipped: ""))

        let noDmg = Data(#"{"tag_name":"v2.1.0","assets":[{"name":"other.zip","browser_download_url":"https://x.com/o.zip"}]}"#.utf8)
        XCTAssertThrowsError(try UpdateChecker.parsePayload(noDmg))
    }

    func testUpdateApplierScriptContainsHdiutilAndDitto() {
        let script = UpdateApplier.macOSReplaceScript(pid: 999, dmgPath: "/tmp/DarkLab.dmg", mountPoint: "/tmp/mnt")
        XCTAssertTrue(script.contains("hdiutil attach \"/tmp/DarkLab.dmg\""))
        XCTAssertTrue(script.contains("ditto \"$APP\" \"/Applications/DarkLab.app\""))
        XCTAssertTrue(script.contains("open \"/Applications/DarkLab.app\""))
    }
}
