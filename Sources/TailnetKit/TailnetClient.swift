import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum TailnetClientState: Equatable, Sendable {
    case idle
    case starting
    case reconnecting
    case requiresAuthentication(URL)
    case running(TailnetNodeStatus)
    case failed(String)
    case stopped
}

public enum TailnetClientEvent: Equatable, Sendable {
    case stateChanged(TailnetClientState)
    case authenticationRequired(URL)
    case reconnected(TailnetNodeStatus)
    case failed(String)
}

public final class TailnetClient {
    public let configuration: TailnetConfiguration
    public let events: AsyncStream<TailnetClientEvent>

    private let engine: EmbeddedTailscaleEngine
    private var proxy: TailnetLoopbackProxy?
    private let eventContinuation: AsyncStream<TailnetClientEvent>.Continuation

    public private(set) var state: TailnetClientState = .idle

    public init(
        configuration: TailnetConfiguration,
        engine: EmbeddedTailscaleEngine = LibtailscaleEngine()
    ) {
        self.configuration = configuration
        self.engine = engine
        var continuation: AsyncStream<TailnetClientEvent>.Continuation!
        self.events = AsyncStream { streamContinuation in
            continuation = streamContinuation
        }
        self.eventContinuation = continuation
    }

    @discardableResult
    public func start() async throws -> TailnetNodeStatus {
        try configuration.validate()
        try configuration.prepareStateDirectory()
        setState(.starting)

        try await engine.start(configuration: configuration)
        let status = try await engine.status()
        return try await handleStartedStatus(status)
    }

    @discardableResult
    public func completeInteractiveAuthentication() async throws -> TailnetNodeStatus {
        do {
            return try await finishStartup()
        } catch {
            setFailure(error.localizedDescription)
            throw error
        }
    }

    @discardableResult
    public func ensureReady() async throws -> TailnetLoopbackProxy {
        switch state {
        case .idle, .stopped, .failed(_):
            let status = try await start()
            if let browseToURL = status.browseToURL {
                throw TailnetError.authenticationRequired(browseToURL)
            }
        case .requiresAuthentication(let url):
            eventContinuation.yield(.authenticationRequired(url))
            throw TailnetError.authenticationRequired(url)
        case .starting, .reconnecting, .running:
            break
        }

        let status = try await refreshStatus(autoReconnect: true)
        if let browseToURL = status.browseToURL {
            throw TailnetError.authenticationRequired(browseToURL)
        }
        return try loopbackProxy()
    }

    public func data(
        for request: URLRequest,
        baseConfiguration: URLSessionConfiguration = .default
    ) async throws -> (Data, URLResponse) {
        let proxy = try await ensureReady()
        let session = URLSession(configuration: baseConfiguration.applyingTailnetProxy(proxy))
        return try await session.data(for: request)
    }

    public func data(
        from url: URL,
        baseConfiguration: URLSessionConfiguration = .default
    ) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url), baseConfiguration: baseConfiguration)
    }

    @discardableResult
    public func refreshStatus(autoReconnect: Bool = true) async throws -> TailnetNodeStatus {
        do {
            let status = try await engine.status()

            if status.isUsable {
                proxy = try await engine.loopbackProxy()
                setState(.running(status))
                return status
            }

            if let browseToURL = status.browseToURL {
                proxy = nil
                setState(.requiresAuthentication(browseToURL))
                eventContinuation.yield(.authenticationRequired(browseToURL))
                return status
            }

            if !autoReconnect {
                proxy = nil
                setFailure("Tailscale backend state is \(status.backendState.rawValue).")
                return status
            }

            return try await reconnect()
        } catch {
            if autoReconnect {
                return try await reconnect()
            }
            proxy = nil
            setFailure(error.localizedDescription)
            throw error
        }
    }

    @discardableResult
    public func reconnect() async throws -> TailnetNodeStatus {
        setState(.reconnecting)
        proxy = nil
        await engine.stop()

        do {
            try await engine.start(configuration: configuration)
            let status = try await engine.status()
            let readyStatus = try await handleStartedStatus(status)
            eventContinuation.yield(.reconnected(readyStatus))
            return readyStatus
        } catch {
            setFailure(error.localizedDescription)
            throw error
        }
    }

    public func cancelInteractiveAuthentication() async throws {
        try await engine.cancelInteractiveAuthentication()
        await engine.stop()
        proxy = nil
        setState(.stopped)
    }

    public func stop() async {
        await engine.stop()
        proxy = nil
        setState(.stopped)
    }

    public func clearStoredState() async throws {
        await stop()
        try configuration.clearStoredState()
    }

    public func shouldRoute(_ url: URL) -> Bool {
        configuration.routePolicy.shouldRoute(url)
    }

    public func loopbackProxy() throws -> TailnetLoopbackProxy {
        guard let proxy else {
            throw TailnetError.proxyUnavailable
        }
        return proxy
    }

    public func proxiedURLSessionConfiguration(
        base: URLSessionConfiguration = .default
    ) throws -> URLSessionConfiguration {
        try base.applyingTailnetProxy(loopbackProxy())
    }

    private func finishStartup() async throws -> TailnetNodeStatus {
        let readyStatus = try await engine.waitUntilReady()
        let loopbackProxy = try await engine.loopbackProxy()
        proxy = loopbackProxy
        setState(.running(readyStatus))
        return readyStatus
    }

    private func handleStartedStatus(_ status: TailnetNodeStatus) async throws -> TailnetNodeStatus {
        if let browseToURL = status.browseToURL {
            proxy = nil
            setState(.requiresAuthentication(browseToURL))
            eventContinuation.yield(.authenticationRequired(browseToURL))
            return status
        }

        if status.backendState == .needsLogin {
            let error = TailnetError.tailscale("Interactive login is required, but Tailscale did not provide an auth URL.")
            setFailure(error.localizedDescription)
            throw error
        }

        do {
            return try await finishStartup()
        } catch {
            setFailure(error.localizedDescription)
            throw error
        }
    }

    private func setState(_ newState: TailnetClientState) {
        state = newState
        eventContinuation.yield(.stateChanged(newState))
    }

    private func setFailure(_ message: String) {
        setState(.failed(message))
        eventContinuation.yield(.failed(message))
    }
}
