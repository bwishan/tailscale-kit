import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public final class TailnetWebSocketClient {
    private let routePolicy: TailnetRoutePolicy
    private let tailnetSession: URLSession
    private let internetSession: URLSession

    public init(
        routePolicy: TailnetRoutePolicy,
        tailnetSession: URLSession,
        internetSession: URLSession = .shared
    ) {
        self.routePolicy = routePolicy
        self.tailnetSession = tailnetSession
        self.internetSession = internetSession
    }

    public convenience init(
        tailnetClient: TailnetClient,
        baseConfiguration: URLSessionConfiguration = .default
    ) throws {
        let tailnetConfiguration = try tailnetClient.proxiedURLSessionConfiguration(base: baseConfiguration)
        self.init(
            routePolicy: tailnetClient.configuration.routePolicy,
            tailnetSession: URLSession(configuration: tailnetConfiguration),
            internetSession: URLSession(configuration: baseConfiguration)
        )
    }

    public func webSocketTask(with url: URL) -> URLSessionWebSocketTask {
        let session = routePolicy.shouldRoute(url) ? tailnetSession : internetSession
        return session.webSocketTask(with: url)
    }

    public func webSocketTask(with request: URLRequest) throws -> URLSessionWebSocketTask {
        guard let url = request.url else {
            throw TailnetError.invalidConfiguration("URLRequest must contain a URL")
        }

        let session = routePolicy.shouldRoute(url) ? tailnetSession : internetSession
        return session.webSocketTask(with: request)
    }
}
