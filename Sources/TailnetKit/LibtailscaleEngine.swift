import Foundation

#if canImport(CTailscale)
import CTailscale
#endif

public final class LibtailscaleEngine: EmbeddedTailscaleEngine {
    public static var isAvailable: Bool {
        #if canImport(CTailscale)
        true
        #else
        false
        #endif
    }

    #if canImport(CTailscale)
    private var handle: tailscale = 0
    private var cachedProxy: TailnetLoopbackProxy?
    private var authentication: TailnetConfiguration.Authentication = .existingStateOnly
    private var didStartInteractiveLogin = false
    #endif

    public init() {}

    public func start(configuration: TailnetConfiguration) async throws {
        try configuration.validate()

        #if canImport(CTailscale)
        authentication = configuration.authentication
        didStartInteractiveLogin = false

        if handle == 0 {
            handle = tailscale_new()
        }

        try setCString(configuration.dataDirectory.path) { tailscale_set_dir(handle, $0) }
        try setCString(configuration.nodeName) { tailscale_set_hostname(handle, $0) }
        try setCString(configuration.controlURL.absoluteString) { tailscale_set_control_url(handle, $0) }
        try check(tailscale_set_ephemeral(handle, configuration.ephemeral ? 1 : 0))

        switch configuration.authentication {
        case .authKey(let authKey):
            try setCString(authKey) { tailscale_set_authkey(handle, $0) }
        case .interactive, .existingStateOnly:
            break
        }

        try check(tailscale_start(handle))
        if case .interactive = configuration.authentication {
            cachedProxy = try await loopbackProxy()
        }
        #else
        throw TailnetError.nativeRuntimeUnavailable(
            "Add a CTailscale binary target built from github.com/tailscale/libtailscale, or inject a custom EmbeddedTailscaleEngine."
        )
        #endif
    }

    public func waitUntilReady() async throws -> TailnetNodeStatus {
        #if canImport(CTailscale)
        try await Task.detached { [handle] in
            try Self.checkStatic(tailscale_up(handle), handle: handle)
        }.value
        return try await status()
        #else
        throw TailnetError.nativeRuntimeUnavailable(
            "The default engine cannot become ready without libtailscale."
        )
        #endif
    }

    public func status() async throws -> TailnetNodeStatus {
        #if canImport(CTailscale)
        if let cachedProxy {
            return try await localAPIStatus(proxy: cachedProxy)
        }

        var buffer = [CChar](repeating: 0, count: 512)
        let code = tailscale_getips(handle, &buffer, buffer.count)
        try check(code)
        let ips = String(cString: buffer)
            .split(separator: ",")
            .map(String.init)
            .filter { !$0.isEmpty && $0 != "<nil>" }
        return TailnetNodeStatus(backendState: .running, tailscaleIPs: ips)
        #else
        throw TailnetError.nativeRuntimeUnavailable(
            "The default engine cannot report status without libtailscale."
        )
        #endif
    }

    public func loopbackProxy() async throws -> TailnetLoopbackProxy {
        #if canImport(CTailscale)
        if let cachedProxy {
            return cachedProxy
        }

        var address = [CChar](repeating: 0, count: 256)
        var proxyCredential = [CChar](repeating: 0, count: 33)
        var localAPICredential = [CChar](repeating: 0, count: 33)
        try check(tailscale_loopback(handle, &address, address.count, &proxyCredential, &localAPICredential))

        let proxy = try TailnetLoopbackProxy(
            address: String(cString: address),
            proxyCredential: String(cString: proxyCredential),
            localAPICredential: String(cString: localAPICredential)
        )
        cachedProxy = proxy
        return proxy
        #else
        throw TailnetError.nativeRuntimeUnavailable(
            "The default engine cannot create a loopback proxy without libtailscale."
        )
        #endif
    }

    public func cancelInteractiveAuthentication() async throws {
        #if canImport(CTailscale)
        if let cachedProxy {
            try await TailnetLocalAPIHTTPClient(proxy: cachedProxy).resetAuthentication()
        }
        #else
        throw TailnetError.nativeRuntimeUnavailable(
            "The default engine cannot cancel authentication without libtailscale."
        )
        #endif
    }

    public func stop() async {
        #if canImport(CTailscale)
        if handle != 0 {
            _ = tailscale_close(handle)
            handle = 0
            cachedProxy = nil
        }
        #endif
    }

    #if canImport(CTailscale)
    private func localAPIStatus(proxy: TailnetLoopbackProxy) async throws -> TailnetNodeStatus {
        let client = TailnetLocalAPIHTTPClient(proxy: proxy)
        let data = try await client.statusData()
        let status = try LocalAPIStatusDecoder().decode(data)

        guard case .interactive = authentication,
              status.backendState == .needsLogin,
              status.browseToURL == nil else {
            return status
        }

        if !didStartInteractiveLogin {
            try await client.startInteractiveLogin()
            didStartInteractiveLogin = true
        }

        return try await pollForInteractiveAuthURL(client: client, fallback: status)
    }

    private func pollForInteractiveAuthURL(
        client: TailnetLocalAPIHTTPClient,
        fallback: TailnetNodeStatus
    ) async throws -> TailnetNodeStatus {
        var latest = fallback
        for _ in 0..<60 {
            try await Task.sleep(nanoseconds: 500_000_000)
            let data = try await client.statusData()
            latest = try LocalAPIStatusDecoder().decode(data)
            if latest.browseToURL != nil || latest.backendState == .running {
                return latest
            }
        }
        return latest
    }

    private func setCString(_ value: String, call: (UnsafePointer<CChar>) -> Int32) throws {
        try value.withCString { pointer in
            try check(call(pointer))
        }
    }

    private func check(_ code: Int32) throws {
        try Self.checkStatic(code, handle: handle)
    }

    private static func checkStatic(_ code: Int32, handle: tailscale) throws {
        guard code == 0 else {
            var buffer = [CChar](repeating: 0, count: 4096)
            if handle != 0 {
                _ = tailscale_errmsg(handle, &buffer, buffer.count)
            }
            let message = String(cString: buffer)
            throw TailnetError.tailscale(message.isEmpty ? "libtailscale returned \(code)" : message)
        }
    }
    #endif
}
