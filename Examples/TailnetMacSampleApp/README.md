# TailnetMacSampleApp

This is a native macOS SwiftUI sample app for TailnetKit. It uses the same embedded `libtailscale` runtime as the iOS sample, but opens the Tailscale auth URL in the host Mac browser so platform passkeys can be used normally.

Use **Cancel Pending Auth** to abort an in-progress browser auth attempt. Use **Drop Auth** to remove stored auth while preserving the local node key/state. Use **Generate New Key** to clear local node key/state so the next connection creates a new Tailscale node key. The URL tester accepts any `http` or `https` URL and reports HTTP 200 or the returned status/error.

The **URL Tester** field only fetches and dumps response content. The **Embedded Browser** pane has its own URL field and **Load in Embedded Browser** button for `WKWebView` navigation through the embedded Tailscale SOCKS proxy.

Build the native runtime first:

```bash
Scripts/build-ctailscale.sh
```

Then build and run the app with Xcode or:

```bash
xcodebuild -project Examples/TailnetMacSampleApp/TailnetMacSampleApp.xcodeproj \
  -target TailnetMacSampleApp \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  SYMROOT="$PWD/Examples/TailnetMacSampleApp/build" \
  OBJROOT="$PWD/Examples/TailnetMacSampleApp/build" \
  ARCHS=arm64 \
  CODE_SIGNING_ALLOWED=NO build
```
