import XCTest
@testable import TailnetKit

final class TailnetLoopbackProxyTests: XCTestCase {
    func testParsesLoopbackProxyAddress() throws {
        let proxy = try TailnetLoopbackProxy(
            address: "127.0.0.1:54321",
            proxyCredential: "proxy-secret",
            localAPICredential: "local-secret"
        )

        XCTAssertEqual(proxy.host, "127.0.0.1")
        XCTAssertEqual(proxy.port, 54321)
        XCTAssertEqual(proxy.address, "127.0.0.1:54321")
        XCTAssertEqual(proxy.localAPIStatusURL.absoluteString, "http://127.0.0.1:54321/localapi/v0/status")
    }

    func testParsesBracketedIPv6ProxyAddress() throws {
        let proxy = try TailnetLoopbackProxy(
            address: "[::1]:5555",
            proxyCredential: "proxy-secret",
            localAPICredential: "local-secret"
        )

        XCTAssertEqual(proxy.host, "::1")
        XCTAssertEqual(proxy.port, 5555)
        XCTAssertEqual(proxy.address, "[::1]:5555")
        XCTAssertEqual(proxy.localAPIStatusURL.absoluteString, "http://[::1]:5555/localapi/v0/status")
    }

    func testBuildsSOCKSProxyDictionary() throws {
        let proxy = TailnetLoopbackProxy(
            host: "127.0.0.1",
            port: 54321,
            proxyCredential: "proxy-secret",
            localAPICredential: "local-secret"
        )

        XCTAssertEqual(proxy.connectionProxyDictionary["SOCKSEnable"] as? Int, 1)
        XCTAssertEqual(proxy.connectionProxyDictionary["SOCKSProxy"] as? String, "127.0.0.1")
        XCTAssertEqual(proxy.connectionProxyDictionary["SOCKSPort"] as? Int, 54321)
        XCTAssertEqual(proxy.connectionProxyDictionary["SOCKSUser"] as? String, "tsnet")
        XCTAssertEqual(proxy.connectionProxyDictionary["SOCKSPassword"] as? String, "proxy-secret")
    }

    func testRejectsInvalidProxyAddress() throws {
        XCTAssertThrowsError(
            try TailnetLoopbackProxy(
                address: "127.0.0.1",
                proxyCredential: "proxy-secret",
                localAPICredential: "local-secret"
            )
        )
    }
}
