import XCTest
@testable import TailnetKit

final class TailnetRoutePolicyTests: XCTestCase {
    func testRoutesExactHostOnly() throws {
        let policy = TailnetRoutePolicy(hosts: ["Api.Example.Ts.Net."])

        XCTAssertTrue(policy.shouldRoute(URL(string: "https://api.example.ts.net/v1")!))
        XCTAssertTrue(policy.shouldRoute(host: "API.EXAMPLE.TS.NET"))
        XCTAssertFalse(policy.shouldRoute(URL(string: "https://other.example.ts.net/v1")!))
        XCTAssertFalse(policy.shouldRoute(URL(string: "https://example.com/v1")!))
    }

    func testRoutesDomainSuffix() throws {
        let policy = TailnetRoutePolicy(suffixes: [".example.ts.net"])

        XCTAssertTrue(policy.shouldRoute(host: "api.example.ts.net"))
        XCTAssertTrue(policy.shouldRoute(host: "example.ts.net"))
        XCTAssertFalse(policy.shouldRoute(host: "notexample.ts.net"))
    }

    func testRouteEverythingMatchesAnyHost() throws {
        XCTAssertTrue(TailnetRoutePolicy.all.shouldRoute(host: "github.com"))
    }

    func testRouteNoneMatchesNoHosts() throws {
        XCTAssertFalse(TailnetRoutePolicy.none.shouldRoute(host: "api.example.ts.net"))
    }
}
