import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol URLDataLoading {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: URLDataLoading {}

public final class TailnetHTTPClient {
    private let routePolicy: TailnetRoutePolicy
    private let tailnetLoader: URLDataLoading
    private let internetLoader: URLDataLoading

    public init(
        routePolicy: TailnetRoutePolicy,
        tailnetLoader: URLDataLoading,
        internetLoader: URLDataLoading = URLSession.shared
    ) {
        self.routePolicy = routePolicy
        self.tailnetLoader = tailnetLoader
        self.internetLoader = internetLoader
    }

    public convenience init(
        tailnetClient: TailnetClient,
        baseConfiguration: URLSessionConfiguration = .default
    ) throws {
        let tailnetConfiguration = try tailnetClient.proxiedURLSessionConfiguration(base: baseConfiguration)
        self.init(
            routePolicy: tailnetClient.configuration.routePolicy,
            tailnetLoader: URLSession(configuration: tailnetConfiguration),
            internetLoader: URLSession(configuration: baseConfiguration)
        )
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        guard let url = request.url else {
            throw TailnetError.invalidConfiguration("URLRequest must contain a URL")
        }

        let loader = routePolicy.shouldRoute(url) ? tailnetLoader : internetLoader
        return try await loader.data(for: request)
    }

    public func data(from url: URL) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url))
    }
}
