import Foundation

#if canImport(Network) && canImport(WebKit)
import Network
import WebKit

@available(iOS 17.0, macOS 14.0, *)
public extension TailnetLoopbackProxy {
    var networkProxyConfiguration: ProxyConfiguration {
        let endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(host),
            port: NWEndpoint.Port(rawValue: UInt16(port))!
        )
        let configuration = ProxyConfiguration(socksv5Proxy: endpoint)
        configuration.applyCredential(username: username, password: proxyCredential)
        return configuration
    }
}

@available(iOS 17.0, macOS 14.0, *)
public enum TailnetWebViewConfiguration {
    public static func make(
        proxy: TailnetLoopbackProxy,
        dataStore: WKWebsiteDataStore = .nonPersistent()
    ) -> WKWebViewConfiguration {
        dataStore.proxyConfigurations = [proxy.networkProxyConfiguration]

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        return configuration
    }
}
#endif
