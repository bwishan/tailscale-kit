import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public extension URLSessionConfiguration {
    func applyingTailnetProxy(_ proxy: TailnetLoopbackProxy) -> URLSessionConfiguration {
        guard let configuration = copy() as? URLSessionConfiguration else {
            preconditionFailure("URLSessionConfiguration.copy() returned an unexpected type")
        }
        configuration.connectionProxyDictionary = proxy.connectionProxyDictionary
        return configuration
    }

    static func tailnetKit(
        proxy: TailnetLoopbackProxy,
        base: URLSessionConfiguration = .default
    ) -> URLSessionConfiguration {
        base.applyingTailnetProxy(proxy)
    }
}
