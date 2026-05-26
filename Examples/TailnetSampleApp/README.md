# TailnetSampleApp

This folder contains a runnable SwiftUI iOS sample app that uses TailnetKit to route URL fetches and embedded browser traffic through an embedded Tailscale node.

Build the native runtime first:

```bash
Scripts/build-ctailscale.sh
```

Then build and run the app with Xcode or:

```bash
xcodebuild -project Examples/TailnetSampleApp/TailnetSampleApp.xcodeproj \
  -target TailnetSampleApp \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

The app starts the embedded node, opens the browser auth URL when Tailscale requires user login, and lets you test any `http` or `https` URL. It reports HTTP 200 as success and shows the response/error otherwise.

Use **Cancel Pending Auth** to abort an in-progress browser auth attempt. Use **Drop Auth** to remove stored auth while preserving the local node key/state. Use **Generate New Key** to clear local node key/state so the next connection creates a new Tailscale node key.

The **URL Tester** field only fetches and dumps response content. The **Embedded Browser** card has its own URL field and **Load in Embedded Browser** button for `WKWebView` navigation through the embedded Tailscale SOCKS proxy.
