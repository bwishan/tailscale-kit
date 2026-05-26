import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import TailnetKit

final class TailnetClientTests: XCTestCase {
    func testStartReturnsAuthenticationStateWhenBrowserAuthIsRequired() async throws {
        let authURL = URL(string: "https://login.tailscale.com/a/abc")!
        let engine = MockEngine(
            status: TailnetNodeStatus(backendState: .needsLogin, browseToURL: authURL)
        )
        let client = TailnetClient(configuration: makeConfiguration(), engine: engine)

        let status = try await client.start()

        XCTAssertEqual(status.browseToURL, authURL)
        XCTAssertEqual(client.state, .requiresAuthentication(authURL))
        XCTAssertTrue(engine.started)
        XCTAssertFalse(engine.waitedUntilReady)
    }

    func testCompletesStartupAndProvidesProxyConfiguration() async throws {
        let proxy = TailnetLoopbackProxy(
            host: "127.0.0.1",
            port: 60000,
            proxyCredential: "proxy-secret",
            localAPICredential: "local-secret"
        )
        let engine = MockEngine(
            status: TailnetNodeStatus(backendState: .running),
            readyStatus: TailnetNodeStatus(backendState: .running, tailscaleIPs: ["100.64.0.1"]),
            proxy: proxy
        )
        let client = TailnetClient(configuration: makeConfiguration(), engine: engine)

        let status = try await client.start()
        let configuration = try client.proxiedURLSessionConfiguration()

        XCTAssertEqual(status.tailscaleIPs, ["100.64.0.1"])
        XCTAssertEqual(client.state, .running(status))
        XCTAssertEqual(configuration.connectionProxyDictionary?["SOCKSProxy"] as? String, "127.0.0.1")
        XCTAssertEqual(configuration.connectionProxyDictionary?["SOCKSPort"] as? Int, 60000)
    }

    func testHTTPClientRoutesOnlyMatchedRequests() async throws {
        let tailnetLoader = RecordingLoader(data: Data("tailnet".utf8))
        let internetLoader = RecordingLoader(data: Data("internet".utf8))
        let client = TailnetHTTPClient(
            routePolicy: TailnetRoutePolicy(hosts: ["private.tailnet.ts.net"]),
            tailnetLoader: tailnetLoader,
            internetLoader: internetLoader
        )

        let tailnetResponse = try await client.data(from: URL(string: "https://private.tailnet.ts.net/api")!).0
        let internetResponse = try await client.data(from: URL(string: "https://example.com/api")!).0

        XCTAssertEqual(String(data: tailnetResponse, encoding: .utf8), "tailnet")
        XCTAssertEqual(String(data: internetResponse, encoding: .utf8), "internet")
        XCTAssertEqual(tailnetLoader.urls, [URL(string: "https://private.tailnet.ts.net/api")!])
        XCTAssertEqual(internetLoader.urls, [URL(string: "https://example.com/api")!])
    }

    func testRefreshStatusKeepsRunningStateWhenHealthy() async throws {
        let engine = MockEngine(
            status: TailnetNodeStatus(backendState: .running),
            readyStatus: TailnetNodeStatus(backendState: .running, tailscaleIPs: ["100.64.0.1"])
        )
        let client = TailnetClient(configuration: makeConfiguration(), engine: engine)
        _ = try await client.start()

        engine.statusQueue = [
            TailnetNodeStatus(backendState: .running, tailscaleIPs: ["100.64.0.2"])
        ]

        let status = try await client.refreshStatus()

        XCTAssertEqual(status.tailscaleIPs, ["100.64.0.2"])
        XCTAssertEqual(client.state, .running(status))
        XCTAssertEqual(engine.startCount, 1)
        XCTAssertEqual(engine.stopCount, 0)
    }

    func testRefreshStatusReconnectsWhenBackendDrops() async throws {
        let engine = MockEngine(
            status: TailnetNodeStatus(backendState: .running),
            readyStatus: TailnetNodeStatus(backendState: .running, tailscaleIPs: ["100.64.0.1"])
        )
        let client = TailnetClient(configuration: makeConfiguration(), engine: engine)
        _ = try await client.start()

        engine.statusQueue = [
            TailnetNodeStatus(backendState: .stopped),
            TailnetNodeStatus(backendState: .running)
        ]
        engine.readyStatus = TailnetNodeStatus(backendState: .running, tailscaleIPs: ["100.64.0.9"])

        let status = try await client.refreshStatus()

        XCTAssertEqual(status.tailscaleIPs, ["100.64.0.9"])
        XCTAssertEqual(client.state, .running(status))
        XCTAssertEqual(engine.stopCount, 1)
        XCTAssertEqual(engine.startCount, 2)
    }

    func testRefreshStatusReportsFailureWhenReconnectFails() async throws {
        let engine = MockEngine(
            status: TailnetNodeStatus(backendState: .running),
            readyStatus: TailnetNodeStatus(backendState: .running, tailscaleIPs: ["100.64.0.1"])
        )
        let client = TailnetClient(configuration: makeConfiguration(), engine: engine)
        _ = try await client.start()

        engine.statusQueue = [TailnetNodeStatus(backendState: .stopped)]
        engine.startError = TailnetError.tailscale("control plane unavailable")

        do {
            _ = try await client.refreshStatus()
            XCTFail("Expected reconnect failure")
        } catch {
            XCTAssertEqual(client.state, .failed(error.localizedDescription))
        }
    }

    func testEnsureReadyStartsFromStoppedUsingStoredState() async throws {
        let engine = MockEngine(
            status: TailnetNodeStatus(backendState: .running),
            readyStatus: TailnetNodeStatus(backendState: .running, tailscaleIPs: ["100.64.0.1"])
        )
        let client = TailnetClient(configuration: makeConfiguration(), engine: engine)

        let proxy = try await client.ensureReady()

        XCTAssertEqual(proxy.host, "127.0.0.1")
        XCTAssertEqual(engine.startCount, 1)
        if case .running(let status) = client.state {
            XCTAssertTrue(status.isUsable)
        } else {
            XCTFail("Expected running state, got \(client.state)")
        }
    }

    func testEnsureReadySurfacesAuthenticationRequiredEvent() async throws {
        let authURL = URL(string: "https://login.tailscale.com/a/reauth")!
        let engine = MockEngine(
            status: TailnetNodeStatus(backendState: .needsLogin, browseToURL: authURL)
        )
        let client = TailnetClient(configuration: makeConfiguration(), engine: engine)

        let eventTask = Task { () -> TailnetClientEvent? in
            for await event in client.events {
                if case .authenticationRequired = event {
                    return event
                }
            }
            return nil
        }

        do {
            _ = try await client.ensureReady()
            XCTFail("Expected authenticationRequired")
        } catch TailnetError.authenticationRequired(let url) {
            XCTAssertEqual(url, authURL)
        }

        let event = await eventTask.value
        XCTAssertEqual(event, .authenticationRequired(authURL))
    }

    private func makeConfiguration() -> TailnetConfiguration {
        TailnetConfiguration(
            nodeName: "TailnetKitTests",
            dataDirectory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
            authentication: .interactive,
            routePolicy: TailnetRoutePolicy(hosts: ["private.tailnet.ts.net"])
        )
    }
}

private final class MockEngine: EmbeddedTailscaleEngine {
    private var initialStatus: TailnetNodeStatus
    var readyStatus: TailnetNodeStatus
    private let proxy: TailnetLoopbackProxy

    var started = false
    var waitedUntilReady = false
    var startCount = 0
    var stopCount = 0
    var statusQueue: [TailnetNodeStatus] = []
    var startError: Error?

    init(
        status: TailnetNodeStatus,
        readyStatus: TailnetNodeStatus = TailnetNodeStatus(backendState: .running),
        proxy: TailnetLoopbackProxy = TailnetLoopbackProxy(
            host: "127.0.0.1",
            port: 54321,
            proxyCredential: "proxy-secret",
            localAPICredential: "local-secret"
        )
    ) {
        self.initialStatus = status
        self.readyStatus = readyStatus
        self.proxy = proxy
    }

    func start(configuration: TailnetConfiguration) async throws {
        if let startError {
            throw startError
        }
        started = true
        startCount += 1
    }

    func waitUntilReady() async throws -> TailnetNodeStatus {
        waitedUntilReady = true
        return readyStatus
    }

    func status() async throws -> TailnetNodeStatus {
        if !statusQueue.isEmpty {
            return statusQueue.removeFirst()
        }
        return initialStatus
    }

    func loopbackProxy() async throws -> TailnetLoopbackProxy {
        proxy
    }

    func cancelInteractiveAuthentication() async throws {}

    func stop() async {
        stopCount += 1
    }
}

private final class RecordingLoader: URLDataLoading {
    private let data: Data
    private(set) var urls: [URL] = []

    init(data: Data) {
        self.data = data
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        urls.append(request.url!)
        return (data, URLResponse(url: request.url!, mimeType: nil, expectedContentLength: data.count, textEncodingName: nil))
    }
}
