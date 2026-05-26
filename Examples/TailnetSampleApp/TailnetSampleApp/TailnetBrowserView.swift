import SwiftUI
import TailnetKit
import WebKit

struct TailnetBrowserView: UIViewRepresentable {
    let url: URL?
    let proxy: TailnetLoopbackProxy?

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: configuration())
        webView.navigationDelegate = context.coordinator
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard let url else {
            return
        }
        webView.load(URLRequest(url: url))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func configuration() -> WKWebViewConfiguration {
        guard let proxy else {
            return WKWebViewConfiguration()
        }

        if #available(iOS 17.0, *) {
            return TailnetWebViewConfiguration.make(proxy: proxy)
        }
        return WKWebViewConfiguration()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            NSLog("TailnetSampleApp: embedded browser navigation failed: %@", error.localizedDescription)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            NSLog("TailnetSampleApp: embedded browser provisional navigation failed: %@", error.localizedDescription)
        }
    }
}
