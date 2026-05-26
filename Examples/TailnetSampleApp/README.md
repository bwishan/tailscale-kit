# TailnetSampleApp

This folder contains the source for a minimal SwiftUI iOS sample that uses TailnetKit to route one host through an embedded Tailscale node.

To run it in Xcode:

1. Create a new iOS App target named `TailnetSampleApp`.
2. Add this package as a local package dependency.
3. Add the Swift files in `TailnetSampleApp/` to the app target.
4. Run `Scripts/build-ctailscale.sh` from the repository root to build the `CTailscale` binary target.
5. Set `targetHost` in `TailnetViewModel.swift` to a real tailnet host.

The app starts the embedded node, opens the browser auth URL when Tailscale requires user login, and lets you test any `http` or `https` URL. It reports HTTP 200 as success and shows the response/error otherwise.

Use **Cancel Pending Auth** to abort an in-progress browser auth attempt. Use **Drop Auth** to remove stored auth while preserving the local node key/state. Use **Generate New Key** to clear local node key/state so the next connection creates a new Tailscale node key.

The **URL Tester** field only fetches and dumps response content. The **Embedded Browser** card has its own URL field and **Load in Embedded Browser** button for `WKWebView` navigation through the embedded Tailscale SOCKS proxy.
