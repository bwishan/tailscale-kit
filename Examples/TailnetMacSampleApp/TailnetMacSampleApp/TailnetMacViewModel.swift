import AppKit
import Foundation
import TailnetKit

@MainActor
final class TailnetMacViewModel: ObservableObject {
    @Published var statusText = "Disconnected"
    @Published var responseText = "No response yet"
    @Published var showingError = false
    @Published var errorMessage = ""
    @Published var isConnecting = false
    @Published var isReconnecting = false
    @Published var isFetching = false
    @Published var isLoadingBrowser = false
    @Published var isReady = false
    @Published var canCancelAuthentication = false
    @Published var hasConnectionError = false
    @Published var authURL: URL?
    @Published var requestURLString = ""
    @Published var browserURLString = ""
    @Published var lastFetchInfo = "No fetch yet"
    @Published var browserURL: URL?
    @Published var browserProxy: TailnetLoopbackProxy?
    @Published var browserReloadID = UUID()
    @Published var tailnetIPs: [String] = []
    @Published var eventLogs: [String] = [
        "TailnetKit initialized",
        "Node keys persist across reconnects"
    ]

    private var client: TailnetClient?
    private var didRequestAuthenticationCancellation = false
    private var healthMonitorTask: Task<Void, Never>?
    private var eventMonitorTask: Task<Void, Never>?

    func connect() async {
        isConnecting = true
        isReconnecting = false
        canCancelAuthentication = false
        hasConnectionError = false
        didRequestAuthenticationCancellation = false
        authURL = nil
        defer { isConnecting = false }

        statusText = "Starting embedded Tailscale..."
        log("Starting userspace WireGuard")

        do {
            let configuration = try makeConfiguration()
            let client = TailnetClient(configuration: configuration, engine: LibtailscaleEngine())
            let status = try await client.start()
            self.client = client
            startEventMonitoring(client)

            if let authURL = status.browseToURL {
                self.authURL = authURL
                statusText = "Waiting for browser auth"
                canCancelAuthentication = true
                log("Awaiting browser authorization")
                open(authURL)
                let readyStatus = try await client.completeInteractiveAuthentication()
                canCancelAuthentication = false
                self.authURL = nil
                log("Browser authorization confirmed")
                try configureReadyClient(client, status: readyStatus)
            } else {
                try configureReadyClient(client, status: status)
            }
        } catch {
            canCancelAuthentication = false
            isReconnecting = false
            if didRequestAuthenticationCancellation {
                resetRuntimeState(status: "Disconnected")
                log("Pending auth cancelled")
                return
            }
            isReady = false
            hasConnectionError = true
            statusText = "Error: connection failed"
            log("Connection failed: \(error.localizedDescription)")
            show(error)
        }
    }

    func dropAuthentication() async {
        do {
            didRequestAuthenticationCancellation = true
            if let client {
                try await client.cancelInteractiveAuthentication()
            }
            try Self.authStorage.clearStoredAuth()
            resetRuntimeState(status: "Stored auth dropped")
            responseText = "No response yet"
            log("Stored auth dropped; node key state preserved")
        } catch {
            log("Drop auth failed: \(error.localizedDescription)")
            show(error)
        }
    }

    func generateNewNodeKey() async {
        do {
            await client?.stop()
            try Self.authStorage.clearNodeState()
            resetRuntimeState(status: "New key will be generated on connect")
            responseText = "No response yet"
            log("Local node key state cleared; next connect generates a new key")
        } catch {
            log("Generate key failed: \(error.localizedDescription)")
            show(error)
        }
    }

    func cancelAuthentication() async {
        guard let client else { return }

        do {
            didRequestAuthenticationCancellation = true
            statusText = "Cancelling authentication..."
            try await client.cancelInteractiveAuthentication()
            resetRuntimeState(status: "Disconnected")
            log("Pending auth cancelled")
        } catch {
            log("Cancel auth failed: \(error.localizedDescription)")
            show(error)
        }
    }

    func disconnect() async {
        await client?.stop()
        resetRuntimeState(status: "Disconnected")
        log("Tunnel disconnected; node key state preserved")
    }

    func openInEmbeddedBrowser() async {
        isLoadingBrowser = true
        defer { isLoadingBrowser = false }

        guard let url = validatedBrowserURL() else {
            show(TailnetError.invalidConfiguration("Enter a valid http or https URL"))
            return
        }

        do {
            let client = try activeClient()
            TailnetTestIsolation.clearURLSessionState()
            await TailnetTestIsolation.clearWebKitData()
            _ = try await client.ensureReady()
            try syncReadyState(from: client)
        } catch {
            updateErrorState(error)
            log("Browser load blocked: \(error.localizedDescription)")
            return
        }

        browserURL = url
        browserReloadID = UUID()
        log("Embedded browser opened: \(url.absoluteString)")
    }

    func fetchURL() async {
        isFetching = true
        defer { isFetching = false }

        guard let url = validatedRequestURL() else {
            show(TailnetError.invalidConfiguration("Enter a valid http or https URL"))
            return
        }

        do {
            let startedAt = timestamp()
            responseText = "Cleared for clean fetch...\nStarted \(startedAt)"
            lastFetchInfo = "Fetching \(startedAt)"
            let client = try activeClient()
            log("GET \(url.absoluteString)")
            TailnetTestIsolation.clearURLSessionState()
            let (data, response) = try await client.data(
                from: url,
                baseConfiguration: TailnetTestIsolation.cleanURLSessionConfiguration()
            )
            try syncReadyState(from: client)
            responseText = format(data: data, response: response)
            if let httpResponse = response as? HTTPURLResponse {
                lastFetchInfo = "Last fetch \(timestamp()) · HTTP \(httpResponse.statusCode)"
                log("\(httpResponse.statusCode) \(HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode))")
            }
        } catch {
            lastFetchInfo = "Last fetch \(timestamp()) · error"
            responseText = "Error: \(error.localizedDescription)"
            updateErrorState(error)
            log("Request failed: \(error.localizedDescription)")
        }
    }

    private func activeClient() throws -> TailnetClient {
        if let client {
            return client
        }

        let client = TailnetClient(configuration: try makeConfiguration(), engine: LibtailscaleEngine())
        self.client = client
        startEventMonitoring(client)
        log("Created client for read-through connect")
        return client
    }

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func copyLogs() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(eventLogs.joined(separator: "\n"), forType: .string)
        log("Logs copied to clipboard")
    }

    func copyIPs() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(tailnetIPs.joined(separator: "\n"), forType: .string)
        log("Tailnet IPs copied to clipboard")
    }

    private func makeConfiguration() throws -> TailnetConfiguration {
        TailnetConfiguration(
            nodeName: "TailnetMacSampleApp",
            dataDirectory: Self.authStorage.dataDirectory,
            authentication: try Self.authStorage.storedAuthentication(fallback: .interactive),
            routePolicy: .tailscaleDNS
        )
    }

    private func validatedRequestURL() -> URL? {
        guard let url = URL(string: requestURLString),
              let scheme = url.scheme,
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return nil
        }
        return url
    }

    private func validatedBrowserURL() -> URL? {
        guard let url = URL(string: browserURLString),
              let scheme = url.scheme,
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return nil
        }
        return url
    }

    private func ensureConnectionReady() async -> Bool {
        guard let client else {
            show(TailnetError.notStarted)
            return false
        }
        guard isReady else { return false }

        isReconnecting = true
        statusText = "Checking tailnet connection..."
        defer { isReconnecting = false }

        do {
            let status = try await client.refreshStatus(autoReconnect: true)
            if let authURL = status.browseToURL {
                self.authURL = authURL
                isReady = false
                canCancelAuthentication = true
                statusText = "Waiting for browser auth"
                log("Reconnect requires browser authorization: \(authURL.absoluteString)")
                return false
            }
            guard status.isUsable else {
                isReady = false
                hasConnectionError = true
                statusText = "Error: backend \(status.backendState.rawValue)"
                log("Reconnect failed: backend \(status.backendState.rawValue)")
                return false
            }
            try configureReadyClient(client, status: status, restartMonitor: true)
            return true
        } catch {
            isReady = false
            hasConnectionError = true
            statusText = "Error: reconnect failed"
            log("Reconnect failed: \(error.localizedDescription)")
            show(error)
            return false
        }
    }

    private func configureReadyClient(
        _ client: TailnetClient,
        status: TailnetNodeStatus,
        restartMonitor: Bool = true
    ) throws {
        browserProxy = try client.loopbackProxy()
        isReady = true
        isReconnecting = false
        hasConnectionError = false
        canCancelAuthentication = false
        tailnetIPs = status.tailscaleIPs
        let ips = status.tailscaleIPs.isEmpty ? "no IPs yet" : status.tailscaleIPs.joined(separator: ", ")
        statusText = "Connected"
        log("Connected with IPs \(ips)")
        if restartMonitor {
            startHealthMonitoring()
        }
    }

    private func resetRuntimeState(status: String) {
        healthMonitorTask?.cancel()
        healthMonitorTask = nil
        eventMonitorTask?.cancel()
        eventMonitorTask = nil
        client = nil
        browserURL = nil
        browserProxy = nil
        authURL = nil
        tailnetIPs = []
        isReady = false
        isReconnecting = false
        canCancelAuthentication = false
        hasConnectionError = false
        statusText = status
    }

    private func format(data: Data, response: URLResponse) -> String {
        let body = String(data: data, encoding: .utf8) ?? "<\(data.count) bytes>"
        if let httpResponse = response as? HTTPURLResponse {
            let result = httpResponse.statusCode == 200 ? "OK" : "Expected 200"
            return "HTTP \(httpResponse.statusCode) \(result)\n\(body)"
        }
        return "Response\n\(body)"
    }

    private func show(_ error: Error) {
        errorMessage = error.localizedDescription
        showingError = true
    }

    private func log(_ message: String) {
        eventLogs.append("\(timestamp())  \(message)")
        if eventLogs.count > 80 {
            eventLogs.removeFirst(eventLogs.count - 80)
        }
    }

    private func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date())
    }

    private func startHealthMonitoring() {
        healthMonitorTask?.cancel()
        healthMonitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                await self?.refreshConnectionInBackground()
            }
        }
    }

    private func startEventMonitoring(_ client: TailnetClient) {
        eventMonitorTask?.cancel()
        eventMonitorTask = Task { [weak self] in
            for await event in client.events {
                self?.handle(event)
            }
        }
    }

    private func handle(_ event: TailnetClientEvent) {
        switch event {
        case .authenticationRequired(let url):
            authURL = url
            isReady = false
            canCancelAuthentication = true
            statusText = "Waiting for browser auth"
            log("Authentication required: \(url.absoluteString)")
        case .reconnected(let status):
            log("Reconnected")
            if let client {
                try? configureReadyClient(client, status: status, restartMonitor: false)
            }
        case .failed(let message):
            isReady = false
            hasConnectionError = true
            statusText = "Error: \(message)"
            log("Connection failed: \(message)")
        case .stateChanged(.reconnecting):
            isReconnecting = true
            statusText = "Reconnecting..."
            log("Reconnecting")
        case .stateChanged:
            break
        }
    }

    private func syncReadyState(from client: TailnetClient) throws {
        switch client.state {
        case .running(let status):
            try configureReadyClient(client, status: status, restartMonitor: false)
        case .requiresAuthentication(let url):
            authURL = url
            isReady = false
            canCancelAuthentication = true
            statusText = "Waiting for browser auth"
            log("Authentication required: \(url.absoluteString)")
        case .failed(let message):
            isReady = false
            hasConnectionError = true
            statusText = "Error: \(message)"
        default:
            break
        }
    }

    private func updateErrorState(_ error: Error) {
        if case TailnetError.authenticationRequired(let url) = error {
            authURL = url
            isReady = false
            canCancelAuthentication = true
            statusText = "Waiting for browser auth"
            log("Authentication required: \(url.absoluteString)")
        } else {
            isReady = false
            hasConnectionError = true
            statusText = "Error: reconnect failed"
        }
    }

    private func refreshConnectionInBackground() async {
        guard isReady, let client else { return }

        do {
            let status = try await client.refreshStatus(autoReconnect: true)
            guard status.isUsable else {
                isReady = false
                hasConnectionError = true
                statusText = "Error: backend \(status.backendState.rawValue)"
                log("Background reconnect failed: backend \(status.backendState.rawValue)")
                return
            }
            try configureReadyClient(client, status: status, restartMonitor: false)
        } catch {
            isReady = false
            hasConnectionError = true
            statusText = "Error: reconnect failed"
            log("Background reconnect failed: \(error.localizedDescription)")
        }
    }

    private static let authStorage = TailnetAuthStorage(
        dataDirectory: TailnetConfiguration.defaultDataDirectory(appName: "TailnetMacSampleApp"),
        authKeyAccount: "TailnetMacSampleApp-auth-key",
        credentialStore: TailnetKeychainCredentialStore(service: "TailnetMacSampleApp")
    )
}
