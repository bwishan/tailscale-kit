import SwiftUI

struct ContentView: View {
    @StateObject private var model = TailnetViewModel()

    var body: some View {
        NavigationView {
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HeaderView()
                        ConnectionCard(model: model)
                        URLTesterCard(model: model)
                        BrowserCard(model: model)
                        LogsCard(model: model)
                    }
                    .padding(16)
                }
            }
            .navigationBarHidden(true)
            .alert(isPresented: $model.showingError) {
                Alert(
                    title: Text("TailnetKit"),
                    message: Text(model.errorMessage),
                    dismissButton: .default(Text("OK"))
                )
            }
            .task {
                await model.connectIfRequestedByEnvironment()
            }
        }
    }
}

private struct HeaderView: View {
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(
                        colors: [TailnetStyle.accent, TailnetStyle.accent.opacity(0.78)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .shadow(color: TailnetStyle.accent.opacity(0.28), radius: 14, x: 0, y: 8)
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text("TailnetKit")
                    .font(.system(size: 34, weight: .bold, design: .default))
                    .tracking(-0.8)
                Text("Userspace Tailscale for app traffic")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 18)
        .padding(.bottom, 4)
    }
}

private struct ConnectionCard: View {
    @ObservedObject var model: TailnetViewModel

    var body: some View {
        TailnetCard(title: "Connection", icon: "lock.shield") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    StatusPill(
                        statusText: model.statusText,
                        isReady: model.isReady,
                        isConnecting: model.isConnecting,
                        isReconnecting: model.isReconnecting,
                        canCancelAuthentication: model.canCancelAuthentication,
                        hasConnectionError: model.hasConnectionError
                    )
                    Spacer()
                }

                Text(model.statusText)
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.35)

                Text(statusDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                VStack(spacing: 10) {
                    if model.isReady {
                        Button(role: .destructive) {
                            Task { await model.disconnect() }
                        } label: {
                            Label("Disconnect", systemImage: "stop.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(TintedButtonStyle(tint: .red))
                    } else {
                        Button {
                            Task { await model.connect() }
                        } label: {
                            Label("Connect", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(model.isConnecting || model.isReconnecting || model.canCancelAuthentication)
                    }

                    HStack {
                        if model.canCancelAuthentication {
                            Button(role: .destructive) {
                                Task { await model.cancelAuthentication() }
                            } label: {
                                Label("Cancel Pending Auth", systemImage: "xmark.circle")
                            }
                            .buttonStyle(TintedButtonStyle(tint: .orange))
                        }

                        Button(role: .destructive) {
                            Task { await model.dropAuthentication() }
                        } label: {
                            Label("Drop Auth", systemImage: "person.crop.circle.badge.xmark")
                        }
                        .buttonStyle(TintedButtonStyle(tint: .red))

                        Button(role: .destructive) {
                            Task { await model.generateNewNodeKey() }
                        } label: {
                            Label("Generate New Key", systemImage: "key")
                        }
                        .buttonStyle(TintedButtonStyle(tint: .red))
                    }
                }
            }
        }
    }

    private var statusDescription: String {
        if model.canCancelAuthentication {
            return "Open the auth URL in your browser to finish signing in."
        }
        if model.isReady {
            return "Routing URL tests and embedded browser traffic through your tailnet."
        }
        return "No active tunnel. Connect to sign in and create an app-scoped node."
    }
}

private struct URLTesterCard: View {
    @ObservedObject var model: TailnetViewModel

    var body: some View {
        TailnetCard(title: "URL Tester", icon: "link") {
            VStack(alignment: .leading, spacing: 14) {
                TextField("https://service.tailnet.ts.net", text: $model.requestURLString)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .font(.system(.callout, design: .monospaced))
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))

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

                ResultPanel(text: model.responseText)
            }
        }
    }
}

private struct BrowserCard: View {
    @ObservedObject var model: TailnetViewModel

    var body: some View {
        TailnetCard(title: "Embedded Browser", icon: "safari") {
            VStack(alignment: .leading, spacing: 12) {
                Text("WKWebView configured with the embedded Tailscale SOCKS proxy.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                TextField("https://service.tailnet.ts.net", text: $model.browserURLString)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .font(.system(.callout, design: .monospaced))
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))

                Button {
                    Task { await model.openInEmbeddedBrowser() }
                } label: {
                    if model.isLoadingBrowser {
                        ProgressView()
                            .controlSize(.small)
                        Text("Loading...")
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Load in Embedded Browser", systemImage: "safari")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(TintedButtonStyle(tint: TailnetStyle.accent))
                .disabled(model.isConnecting || model.isReconnecting || model.isLoadingBrowser || model.canCancelAuthentication)

                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))

                    if model.browserURL == nil {
                        EmptyBrowserState()
                    } else {
                        TailnetBrowserView(url: model.browserURL, proxy: model.browserProxy)
                            .id(model.browserReloadID)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .frame(height: 360)
            }
        }
    }
}

private struct LogsCard: View {
    @ObservedObject var model: TailnetViewModel

    var body: some View {
        TailnetCard(title: "Logs", icon: "terminal") {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    model.copyLogs()
                } label: {
                    Label("Copy Logs", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(TintedButtonStyle(tint: TailnetStyle.accent))

                ForEach(model.eventLogs.suffix(10), id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(line.contains("failed") ? .red : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .background(Color(.label).opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

private struct TailnetCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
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
        .padding(18)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(.separator).opacity(0.35), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.05), radius: 12, x: 0, y: 6)
    }
}

private struct StatusPill: View {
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
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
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
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(TailnetStyle.accent)
            Text("No page loaded")
                .font(.headline)
            Text("Enter a URL and open it in the embedded browser.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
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
            .font(.system(size: 15, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .foregroundStyle(.white)
            .background(TailnetStyle.accent.opacity(configuration.isPressed ? 0.78 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct TintedButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .foregroundStyle(tint)
            .background(tint.opacity(configuration.isPressed ? 0.22 : 0.13), in: RoundedRectangle(cornerRadius: 12))
    }
}
