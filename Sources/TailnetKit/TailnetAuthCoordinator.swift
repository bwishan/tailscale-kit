import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum TailnetAuthenticationState: Equatable, Sendable {
    case notStarted
    case waitingForUser(URL)
    case authenticated(TailnetNodeStatus)
    case stopped
}

public protocol TailnetLocalAPIClient {
    func statusData() async throws -> Data
    func startInteractiveLogin() async throws
    func resetAuthentication() async throws
}

public final class TailnetAuthCoordinator {
    public init() {}

    public func authenticationState(using client: TailnetLocalAPIClient) async throws -> TailnetAuthenticationState {
        try authenticationState(from: await client.statusData())
    }

    public func authenticationState(from data: Data) throws -> TailnetAuthenticationState {
        let status = try LocalAPIStatusDecoder().decode(data)

        if let browseToURL = status.browseToURL {
            return .waitingForUser(browseToURL)
        }

        switch status.backendState {
        case .running:
            return .authenticated(status)
        case .stopped:
            return .stopped
        case .needsLogin:
            throw TailnetError.invalidLocalAPIResponse("LocalAPI reported NeedsLogin without BrowseToURL")
        case .noState, .starting, .unknown:
            return .notStarted
        }
    }
}

public final class TailnetLocalAPIHTTPClient: TailnetLocalAPIClient {
    private let proxy: TailnetLoopbackProxy
    private let session: URLSession

    public init(proxy: TailnetLoopbackProxy, session: URLSession = .shared) {
        self.proxy = proxy
        self.session = session
    }

    public func statusData() async throws -> Data {
        try await data(endpoint: "status", method: "GET")
    }

    public func startInteractiveLogin() async throws {
        _ = try await data(endpoint: "login-interactive", method: "POST")
    }

    public func resetAuthentication() async throws {
        _ = try await data(endpoint: "reset-auth", method: "POST")
    }

    private func data(endpoint: String, method: String) async throws -> Data {
        var request = URLRequest(url: proxy.localAPIURL(endpoint: endpoint))
        request.httpMethod = method
        request.setValue("localapi", forHTTPHeaderField: "Sec-Tailscale")

        let credentials = "\(proxy.username):\(proxy.localAPICredential)"
        let encoded = Data(credentials.utf8).base64EncodedString()
        request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        if let httpResponse = response as? HTTPURLResponse,
           !(200..<300).contains(httpResponse.statusCode) {
            throw TailnetError.tailscale("LocalAPI returned HTTP \(httpResponse.statusCode)")
        }
        return data
    }
}

struct LocalAPIStatusDecoder {
    func decode(_ data: Data) throws -> TailnetNodeStatus {
        do {
            let raw = try JSONDecoder().decode(RawStatus.self, from: data)
            return TailnetNodeStatus(
                backendState: raw.backendStateValue,
                hostname: raw.selfNode?.dnsName,
                tailscaleIPs: raw.selfNode?.tailscaleIPs ?? [],
                browseToURL: raw.browseToURLValue
            )
        } catch {
            throw TailnetError.invalidLocalAPIResponse(error.localizedDescription)
        }
    }
}

private struct RawStatus: Decodable {
    let backendState: String?
    let browseToURL: String?
    let authURL: String?
    let selfNode: RawSelfNode?

    enum CodingKeys: String, CodingKey {
        case backendState = "BackendState"
        case browseToURL = "BrowseToURL"
        case authURL = "AuthURL"
        case selfNode = "Self"
    }

    var backendStateValue: TailnetNodeStatus.BackendState {
        switch backendState?.lowercased() {
        case "running":
            return .running
        case "needslogin", "needs_login":
            return .needsLogin
        case "starting":
            return .starting
        case "stopped":
            return .stopped
        case "nostate", "no_state":
            return .noState
        default:
            return .unknown
        }
    }

    var browseToURLValue: URL? {
        let value = browseToURL ?? authURL
        return value.flatMap(URL.init(string:))
    }
}

private struct RawSelfNode: Decodable {
    let dnsName: String?
    let tailscaleIPs: [String]?

    enum CodingKeys: String, CodingKey {
        case dnsName = "DNSName"
        case tailscaleIPs = "TailscaleIPs"
    }
}
