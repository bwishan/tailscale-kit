import SwiftUI

struct MacContentView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case console = "Console"
        case tester = "URL Tester"
        case browser = "Browser"
        case logs = "Logs"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .console: return "point.3.connected.trianglepath.dotted"
            case .tester: return "link"
            case .browser: return "safari"
            case .logs: return "terminal"
            }
        }
    }

    @StateObject private var model = TailnetMacViewModel()
    @State private var selection: Pane? = .console

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 18) {
                Header()
                SidebarConnectionCard(model: model)
                    .padding(.horizontal, 12)

                List(Pane.allCases, selection: $selection) { pane in
                    Label(pane.rawValue, systemImage: pane.icon)
                        .tag(pane)
                }
                .listStyle(.sidebar)

                Spacer()
                StatusChip(
                    statusText: model.statusText,
                    isReady: model.isReady,
                    isConnecting: model.isConnecting,
                    isReconnecting: model.isReconnecting,
                    canCancelAuthentication: model.canCancelAuthentication,
                    hasConnectionError: model.hasConnectionError
                )
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 250)
        } detail: {
            ZStack {
                Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch selection ?? .console {
                        case .console:
                            ConnectionCard(model: model)
                            ConnectionActionsCard(model: model)
                        case .tester:
                            URLTesterCard(model: model)
                            ResponseCard(responseText: model.responseText)
                        case .browser:
                            BrowserCard(model: model)
                        case .logs:
                            LogsCard(model: model)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 980, alignment: .leading)
                }
            }
            .navigationTitle(selection?.rawValue ?? "Console")
        }
        .alert("TailnetKit", isPresented: $model.showingError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage)
        }
    }
}

private struct Header: View {
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [TailnetStyle.accent, TailnetStyle.accent.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text("TailnetKit")
                    .font(.system(size: 22, weight: .bold))
                Text("Userspace tailnet console")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }
}

private struct SidebarConnectionCard: View {
    @ObservedObject var model: TailnetMacViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 10, height: 10)
                Text(statusLabel)
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(ipv4)
                Text(ipv6)
            }
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
    }

    private var statusLabel: String {
        if model.hasConnectionError { return "Error" }
        if model.isReady { return "Connected" }
        if model.canCancelAuthentication { return "Waiting for Auth" }
        if model.isReconnecting { return "Reconnecting" }
        if model.isConnecting { return "Starting" }
        return "Disconnected"
    }

    private var statusColor: Color {
        if model.hasConnectionError { return .red }
        if model.isReady { return .green }
        if model.canCancelAuthentication { return .orange }
        if model.isConnecting || model.isReconnecting { return TailnetStyle.accent }
        return .secondary
    }

    private var ipv4: String {
        model.tailnetIPs.first(where: { $0.contains(".") }) ?? "IPv4 not assigned"
    }

    private var ipv6: String {
        model.tailnetIPs.first(where: { $0.contains(":") }) ?? "IPv6 not assigned"
    }
}

private struct ConnectionCard: View {
    @ObservedObject var model: TailnetMacViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .center, spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(statusColor.opacity(0.16))
                    Image(systemName: statusIcon)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(statusColor)
                }
                .frame(width: 60, height: 60)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Text(statusTitle)
                            .font(.system(size: 32, weight: .bold))
                            .tracking(-0.7)
                            .lineLimit(1)
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                    }

                    Text(description)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if model.hasConnectionError {
                ErrorCallout(message: model.errorMessage.isEmpty ? "The embedded node could not reconnect. Drop auth or generate a new key if needed." : model.errorMessage)
            } else if model.isReady {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 14),
                        GridItem(.flexible(), spacing: 14)
                    ],
                    spacing: 14
                ) {
                    InfoTile(title: "IPv4", value: ipv4)
                    InfoTile(title: "IPv6", value: ipv6)
                    InfoTile(title: "Backend", value: backendValue, subtitle: backendSubtitle)
                    InfoTile(title: "Node", value: "TailnetMacSampleApp", subtitle: "userspace app node")
                }
            }

            if let authURL = model.authURL {
                AuthCallout(url: authURL, open: model.open)
            }
        }
        .padding(30)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.08), radius: 16, x: 0, y: 8)
    }

    private var statusTitle: String {
        if model.hasConnectionError { return "Error" }
        if model.isReady { return "Connected" }
        if model.canCancelAuthentication { return "Waiting for browser auth" }
        if model.isReconnecting { return "Reconnecting" }
        if model.isConnecting { return "Starting" }
        return "Disconnected"
    }

    private var description: String {
        if model.canCancelAuthentication {
            return "Open the auth URL in your browser to finish signing in."
        }
        if model.isReady {
            return "Routing URL tests and embedded browser traffic through your tailnet."
        }
        if model.hasConnectionError {
            return "The embedded node could not reconnect. Drop auth or generate a new key if needed."
        }
        return "No active tunnel. Connect to create an app-scoped node."
    }

    private var statusIcon: String {
        if model.isReady { return "checkmark.circle" }
        if model.hasConnectionError { return "exclamationmark.triangle" }
        if model.canCancelAuthentication { return "lock.shield" }
        if model.isConnecting || model.isReconnecting { return "clock" }
        return "network"
    }

    private var statusColor: Color {
        if model.hasConnectionError { return .red }
        if model.isReady { return .green }
        if model.canCancelAuthentication { return .orange }
        if model.isConnecting || model.isReconnecting { return TailnetStyle.accent }
        return .secondary
    }

    private var ipv4: String {
        model.tailnetIPs.first(where: { $0.contains(".") }) ?? "Not assigned"
    }

    private var ipv6: String {
        model.tailnetIPs.first(where: { $0.contains(":") }) ?? "Not assigned"
    }

    private var backendValue: String {
        if model.hasConnectionError { return "Error" }
        if model.isReady { return "Running" }
        if model.canCancelAuthentication { return "NeedsLogin" }
        if model.isConnecting || model.isReconnecting { return "Starting" }
        return "Stopped"
    }

    private var backendSubtitle: String {
        model.isReady ? "via embedded tsnet" : "local node state preserved"
    }
}

private struct ConnectionActionsCard: View {
    @ObservedObject var model: TailnetMacViewModel

    var body: some View {
        HStack(spacing: 12) {
            Text("ACTIONS")
                .font(.system(size: 12, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(.secondary)

            if model.hasConnectionError {
                Button {
                    Task { await model.connect() }
                } label: {
                    Label("Retry", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.isConnecting || model.isReconnecting || model.canCancelAuthentication)
            } else if model.isReady {
                Button(role: .destructive) {
                    Task { await model.disconnect() }
                } label: {
                    Label("Disconnect", systemImage: "stop.fill")
                }
                .buttonStyle(TintedButtonStyle(tint: .red))

                Button {
                    model.copyIPs()
                } label: {
                    Label("Copy IPs", systemImage: "doc.on.doc")
                }
                .buttonStyle(SecondaryButtonStyle())
            } else {
                Button {
                    Task { await model.connect() }
                } label: {
                    Label("Connect", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.isConnecting || model.isReconnecting || model.canCancelAuthentication)
            }

            if model.canCancelAuthentication {
                Button(role: .destructive) {
                    Task { await model.cancelAuthentication() }
                } label: {
                    Label("Cancel Pending Auth", systemImage: "xmark.circle")
                }
                .buttonStyle(TintedButtonStyle(tint: .orange))
            }

            Spacer()

            Button(role: .destructive) {
                Task { await model.dropAuthentication() }
            } label: {
                Text("Drop Auth")
            }
            .buttonStyle(PlainDestructiveButtonStyle())

            Button(role: .destructive) {
                Task { await model.generateNewNodeKey() }
            } label: {
                Text("Generate New Key")
            }
            .buttonStyle(PlainDestructiveButtonStyle())
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.06), radius: 12, x: 0, y: 6)
    }
}

private struct InfoTile: View {
    let title: String
    let value: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 0.5)
        }
    }
}

private struct ErrorCallout: View {
    let message: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.red)

            VStack(alignment: .leading, spacing: 4) {
                Text("tnk.controlPlaneRejected")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.red)
                Text(message)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(.red.opacity(0.9))
                    .lineLimit(2)
            }

            Spacer()
        }
        .padding(16)
        .background(Color.red.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct URLTesterCard: View {
    @ObservedObject var model: TailnetMacViewModel

    var body: some View {
        TailnetCard(title: "URL Tester", icon: "link") {
            VStack(alignment: .leading, spacing: 14) {
                TextField("https://service.tailnet.ts.net", text: $model.requestURLString)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))

                HStack {
                    Text(model.lastFetchInfo)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        Task { await model.fetchURL() }
                    } label: {
                        if model.isFetching {
                            ProgressView()
                                .controlSize(.small)
                            Text("Fetching...")
                        } else {
                            Label("Fetch URL", systemImage: "arrow.up.right")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.isConnecting || model.isReconnecting || model.isFetching || model.canCancelAuthentication)
                }
            }
        }
    }
}

private struct BrowserCard: View {
    @ObservedObject var model: TailnetMacViewModel

    var body: some View {
        TailnetCard(title: "Embedded Browser", icon: "safari") {
            VStack(alignment: .leading, spacing: 12) {
                Text("WKWebView configured with the embedded Tailscale SOCKS proxy.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextField("https://service.tailnet.ts.net", text: $model.browserURLString)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))

                Button {
                    Task { await model.openInEmbeddedBrowser() }
                } label: {
                    if model.isLoadingBrowser {
                        ProgressView()
                            .controlSize(.small)
                        Text("Loading...")
                    } else {
                        Label("Load in Embedded Browser", systemImage: "safari")
                    }
                }
                .buttonStyle(TintedButtonStyle(tint: TailnetStyle.accent))
                .disabled(model.isConnecting || model.isReconnecting || model.isLoadingBrowser || model.canCancelAuthentication)

                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))

                    if model.browserURL == nil {
                        EmptyBrowserState()
                    } else {
                        TailnetMacBrowserView(url: model.browserURL, proxy: model.browserProxy)
                            .id(model.browserReloadID)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .frame(minHeight: 520)
            }
        }
    }
}

private struct ResponseCard: View {
    let responseText: String

    var body: some View {
        TailnetCard(title: "Response", icon: "doc.text") {
            ResultPanel(text: responseText)
        }
    }
}

private struct LogsCard: View {
    @ObservedObject var model: TailnetMacViewModel

    var body: some View {
        TailnetCard(title: "Logs", icon: "terminal") {
            VStack(alignment: .leading, spacing: 7) {
                Button {
                    model.copyLogs()
                } label: {
                    Label("Copy Logs", systemImage: "doc.on.doc")
                }
                .buttonStyle(TintedButtonStyle(tint: TailnetStyle.accent))

                ForEach(model.eventLogs.suffix(24), id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(line.contains("failed") ? .red : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(14)
            .background(Color.black.opacity(colorSchemeIsDark ? 0.35 : 0.04), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var colorSchemeIsDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}

private struct AuthCallout: View {
    let url: URL
    let open: (URL) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield")
                .foregroundStyle(.orange)
            Text(url.absoluteString)
                .font(.system(size: 12.5, design: .monospaced))
                .textSelection(.enabled)
            Spacer()
            Button("Open Auth URL") { open(url) }
                .buttonStyle(TintedButtonStyle(tint: .orange))
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct TailnetCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(TailnetStyle.accent)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(TailnetStyle.accent)
                Spacer()
            }
            content
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.08), radius: 16, x: 0, y: 8)
    }
}

private struct StatusChip: View {
    let statusText: String
    let isReady: Bool
    let isConnecting: Bool
    let isReconnecting: Bool
    let canCancelAuthentication: Bool
    let hasConnectionError: Bool

    var body: some View {
        Label(label, systemImage: icon)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var label: String {
        if hasConnectionError { return "Error" }
        if isReady { return "Connected" }
        if canCancelAuthentication { return "Waiting for Auth" }
        if isReconnecting { return "Reconnecting" }
        if isConnecting { return "Starting" }
        if statusText.localizedCaseInsensitiveContains("cleared") { return "Cleared" }
        return "Disconnected"
    }

    private var icon: String {
        switch label {
        case "Connected": return "checkmark.circle.fill"
        case "Error": return "exclamationmark.triangle.fill"
        case "Waiting for Auth", "Starting", "Reconnecting": return "clock.fill"
        default: return "circle"
        }
    }

    private var color: Color {
        switch label {
        case "Connected": return .green
        case "Error": return .red
        case "Waiting for Auth": return .orange
        case "Starting", "Reconnecting": return TailnetStyle.accent
        default: return .secondary
        }
    }
}

private struct ResultPanel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12.5, design: .monospaced))
            .textSelection(.enabled)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(background, in: RoundedRectangle(cornerRadius: 12))
    }

    private var foreground: Color {
        if text.hasPrefix("HTTP 200") { return .green }
        if text.hasPrefix("HTTP") { return .orange }
        if text.hasPrefix("Error") { return .red }
        return .secondary
    }

    private var background: Color { foreground.opacity(0.12) }
}

private struct EmptyBrowserState: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "safari")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(TailnetStyle.accent)
            Text("No page loaded")
                .font(.title3.bold())
            Text("Enter a URL and open it in the embedded browser.")
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

private enum TailnetStyle {
    static let accent = Color(red: 0.31, green: 0.35, blue: 0.85)
}

private struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .foregroundStyle(.white)
            .background(TailnetStyle.accent.opacity(configuration.isPressed ? 0.78 : 1), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct TintedButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .foregroundStyle(tint)
            .background(tint.opacity(configuration.isPressed ? 0.22 : 0.13), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .foregroundStyle(.primary)
            .background(Color.primary.opacity(configuration.isPressed ? 0.10 : 0.04), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.primary.opacity(0.10), lineWidth: 0.5)
            }
    }
}

private struct PlainDestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.red.opacity(configuration.isPressed ? 0.65 : 1))
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
    }
}
