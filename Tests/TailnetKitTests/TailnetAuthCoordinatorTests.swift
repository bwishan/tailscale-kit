import XCTest
@testable import TailnetKit

final class TailnetAuthCoordinatorTests: XCTestCase {
    func testDecodesInteractiveAuthURL() throws {
        let json = """
        {
          "BackendState": "NeedsLogin",
          "BrowseToURL": "https://login.tailscale.com/a/abc"
        }
        """.data(using: .utf8)!

        let state = try TailnetAuthCoordinator().authenticationState(from: json)

        XCTAssertEqual(state, .waitingForUser(URL(string: "https://login.tailscale.com/a/abc")!))
    }

    func testDecodesRunningStatus() throws {
        let json = """
        {
          "BackendState": "Running",
          "Self": {
            "DNSName": "sample.tailnet.ts.net.",
            "TailscaleIPs": ["100.64.0.1", "fd7a:115c:a1e0::1"]
          }
        }
        """.data(using: .utf8)!

        let state = try TailnetAuthCoordinator().authenticationState(from: json)

        XCTAssertEqual(
            state,
            .authenticated(
                TailnetNodeStatus(
                    backendState: .running,
                    hostname: "sample.tailnet.ts.net.",
                    tailscaleIPs: ["100.64.0.1", "fd7a:115c:a1e0::1"]
                )
            )
        )
    }

    func testRejectsNeedsLoginWithoutURL() throws {
        let json = #"{"BackendState":"NeedsLogin"}"#.data(using: .utf8)!

        XCTAssertThrowsError(try TailnetAuthCoordinator().authenticationState(from: json))
    }

    func testLocalAPIHTTPClientSendsRequiredAuthHeaders() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LocalAPIMockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let proxy = TailnetLoopbackProxy(
            host: "127.0.0.1",
            port: 12345,
            proxyCredential: "proxy-secret",
            localAPICredential: "local-secret"
        )
        let client = TailnetLocalAPIHTTPClient(proxy: proxy, session: session)

        LocalAPIMockURLProtocol.handler = { request in
            XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:12345/localapi/v0/status")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Sec-Tailscale"), "localapi")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic dHNuZXQ6bG9jYWwtc2VjcmV0")
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                #"{"BackendState":"Running"}"#.data(using: .utf8)!
            )
        }

        let data = try await client.statusData()

        XCTAssertEqual(String(data: data, encoding: .utf8), #"{"BackendState":"Running"}"#)
    }

    func testLocalAPIHTTPClientCanResetAuthentication() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LocalAPIMockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let proxy = TailnetLoopbackProxy(
            host: "127.0.0.1",
            port: 12345,
            proxyCredential: "proxy-secret",
            localAPICredential: "local-secret"
        )
        let client = TailnetLocalAPIHTTPClient(proxy: proxy, session: session)

        LocalAPIMockURLProtocol.handler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:12345/localapi/v0/reset-auth")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Sec-Tailscale"), "localapi")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic dHNuZXQ6bG9jYWwtc2VjcmV0")
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 204,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data()
            )
        }

        try await client.resetAuthentication()
    }
}

private final class LocalAPIMockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: TailnetError.invalidConfiguration("Missing URLProtocol handler"))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
