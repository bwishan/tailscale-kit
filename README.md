# TailnetKit

TailnetKit is a Swift package spike for embedding a user-mode Tailscale node inside an iOS or macOS app. It is designed for apps that need selected HTTP or WebSocket traffic to reach a user's tailnet without requiring the system-wide Tailscale VPN.

The SDK is structured around a small, mockable `EmbeddedTailscaleEngine` boundary. The default `LibtailscaleEngine` is ready to call a `CTailscale` binary target built from [`tailscale/libtailscale`](https://github.com/tailscale/libtailscale). Tests use a mock engine so app code can be developed without a real tailnet.

## Package layout

```text
Sources/TailnetKit/
  TailnetClient.swift                  High-level node lifecycle facade
  TailnetConfiguration.swift           Node, auth, data-dir, and route options
  TailnetRoutePolicy.swift             Exact-host and suffix routing rules
  TailnetHTTPClient.swift              Optional policy-based request router
  TailnetWebSocketClient.swift         Selects proxied URLSession for WSS
  TailnetAuthCoordinator.swift         LocalAPI auth/status parsing
  TailnetAuthStorage.swift             Keychain auth key + node state helpers
  TailnetTestIsolation.swift           Clean diagnostic fetch/browser helpers
  TailnetWebViewConfiguration.swift    WKWebView proxy configuration
  LibtailscaleEngine.swift             CTailscale/libtailscale adapter seam
Tests/TailnetKitTests/                 Unit tests for routing, auth, proxying
Examples/TailnetSampleApp/             iOS SwiftUI sample app
Examples/TailnetMacSampleApp/          macOS SwiftUI sample app
```

## Intended integration

1. Build the native runtime with `Scripts/build-ctailscale.sh`.
2. Configure `TailnetClient` with the node name, auth mode, state directory, and route policy.
3. Use `TailnetClient.data(for:)` / `data(from:)` for read-through reconnecting HTTP requests, or create policy-based `TailnetHTTPClient` / `TailnetWebSocketClient` wrappers when you need split routing.

```swift
let client = TailnetClient(
    configuration: TailnetConfiguration(
        nodeName: "MyApp",
        authentication: .interactive,
        routePolicy: TailnetRoutePolicy(hosts: ["api.my-tailnet.ts.net"])
    )
)

let status = try await client.start()
if let authURL = status.browseToURL {
    // Open authURL with ASWebAuthenticationSession/SafariViewController.
    try await client.completeInteractiveAuthentication()
}

let (data, _) = try await client.data(from: URL(string: "https://api.my-tailnet.ts.net/health")!)
```

`TailnetClient.data(from:)` sends the request through the embedded Tailscale SOCKS loopback proxy and reconnects first if saved node/auth state is available. If you need split routing, `TailnetHTTPClient` can send only URLs matching `TailnetRoutePolicy` through tailnet while leaving other app traffic on the normal internet session.

## Auth flow

TailnetKit supports three auth modes in configuration:

- `authKey(String)` for managed deployments and automated tests.
- `interactive` for user-driven browser auth.
- `existingStateOnly` for apps that only reconnect with previously stored node state.

The `TailnetAuthCoordinator` understands LocalAPI status responses containing `BackendState`, `BrowseToURL`, `AuthURL`, and `Self`. A production engine should surface the auth URL from Tailscale's ipn bus or LocalAPI so the app can open it with `ASWebAuthenticationSession`.

Pending interactive auth can be aborted with `TailnetClient.cancelInteractiveAuthentication()`. The default engine calls Tailscale LocalAPI `reset-auth` and then closes the embedded node, which lets apps expose a Cancel button instead of leaving a login attempt pending.

For read-through HTTP behavior, use `TailnetClient.data(for:)` or `TailnetClient.data(from:)`. These methods call `ensureReady()` before each request: if the embedded node is stopped or dropped but stored node/auth state exists, the SDK reconnects automatically; if re-auth is required it throws `TailnetError.authenticationRequired` and emits a `TailnetClientEvent.authenticationRequired` event.

For repeatable diagnostics, `TailnetTestIsolation` provides clean URLSession configurations and helpers to clear URLSession/WebKit cookies and caches before a test fetch or embedded browser load. The sample apps call these before every **Fetch URL** and **Load in Embedded Browser** action.

## Stored auth and node state

`libtailscale` persists the embedded node's machine keys and login state in `TailnetConfiguration.dataDirectory`. Reusing the same directory lets future app launches reconnect without another browser auth flow. Use `TailnetConfiguration.clearStoredState()` or `TailnetClient.clearStoredState()` to remove that node state.

For deploy-time auth keys, `TailnetAuthStorage` combines that Tailscale state directory with a `TailnetCredentialStore`. The included `TailnetKeychainCredentialStore` stores auth keys in the platform Keychain:

```swift
let storage = TailnetAuthStorage(
    dataDirectory: TailnetConfiguration.defaultDataDirectory(appName: "MyApp"),
    authKeyAccount: "MyApp-auth-key"
)

try storage.saveAuthKey("tskey-auth-...")

let config = TailnetConfiguration(
    nodeName: "MyApp",
    dataDirectory: storage.dataDirectory,
    authentication: try storage.storedAuthentication(fallback: .interactive),
    routePolicy: .tailscaleDNS
)

// Drop auth only; preserve the node key/state so reconnect can reuse it:
try storage.clearStoredAuth()

// Generate a new node key on next connect; preserve any stored deploy auth key:
try storage.clearNodeState()

// Full reset:
try storage.clear()
```

## Native runtime

The package imports a SwiftPM binary target named `CTailscale` on iOS and macOS. Build it with:

```bash
Scripts/build-ctailscale.sh
```

That script clones `github.com/tailscale/libtailscale`, builds the iOS simulator and arm64 macOS Go archives, compiles the C shim from `tailscale.c`, and creates `Vendor/CTailscale.xcframework`. Add the device `libtailscale_ios.a` slice before distributing to physical iOS devices or TestFlight.

## Current spike status

The Swift SDK, route selection, LocalAPI auth parsing, URLSession proxy configuration, and iOS/macOS sample apps are implemented and tested. The macOS sample opens auth in the host browser so passkeys on the real Mac/phone can be used.

## Embedded browsers

For embedded browsing, TailnetKit uses WebKit's per-data-store proxy support. After the embedded node is connected, get the loopback proxy from `TailnetClient` and create a `WKWebViewConfiguration`:

```swift
let proxy = try client.loopbackProxy()

if #available(iOS 17.0, macOS 14.0, *) {
    let configuration = TailnetWebViewConfiguration.make(proxy: proxy)
    let webView = WKWebView(frame: .zero, configuration: configuration)
    webView.load(URLRequest(url: URL(string: "https://service.tailnet.ts.net")!))
}
```

The proxy is scoped to that `WKWebsiteDataStore`, so only web views created with this configuration use the embedded tailnet path. The sample apps keep URL testing and embedded browsing separate: **URL Tester** fetches and dumps the response body, while **Browser** has its own address field and loads that page through WebKit.
