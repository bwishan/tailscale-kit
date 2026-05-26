import Foundation

public protocol EmbeddedTailscaleEngine: AnyObject {
    func start(configuration: TailnetConfiguration) async throws
    func waitUntilReady() async throws -> TailnetNodeStatus
    func status() async throws -> TailnetNodeStatus
    func loopbackProxy() async throws -> TailnetLoopbackProxy
    func cancelInteractiveAuthentication() async throws
    func stop() async
}

public struct TailnetNodeStatus: Equatable, Sendable {
    public enum BackendState: String, Equatable, Sendable {
        case noState
        case starting
        case needsLogin
        case running
        case stopped
        case unknown
    }

    public var backendState: BackendState
    public var hostname: String?
    public var tailscaleIPs: [String]
    public var browseToURL: URL?

    public init(
        backendState: BackendState,
        hostname: String? = nil,
        tailscaleIPs: [String] = [],
        browseToURL: URL? = nil
    ) {
        self.backendState = backendState
        self.hostname = hostname
        self.tailscaleIPs = tailscaleIPs
        self.browseToURL = browseToURL
    }

    public var isUsable: Bool {
        backendState == .running && browseToURL == nil
    }
}
