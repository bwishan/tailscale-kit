import Foundation

public enum TailnetError: Error, Equatable, LocalizedError {
    case invalidConfiguration(String)
    case nativeRuntimeUnavailable(String)
    case tailscale(String)
    case notStarted
    case authenticationRequired(URL)
    case proxyUnavailable
    case invalidProxyAddress(String)
    case invalidLocalAPIResponse(String)
    case credentialStore(String)

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let message):
            return "Invalid TailnetKit configuration: \(message)"
        case .nativeRuntimeUnavailable(let message):
            return "Native Tailscale runtime unavailable: \(message)"
        case .tailscale(let message):
            return "Tailscale error: \(message)"
        case .notStarted:
            return "The embedded Tailscale node has not been started."
        case .authenticationRequired(let url):
            return "Tailscale authentication is required: \(url.absoluteString)"
        case .proxyUnavailable:
            return "The Tailscale loopback proxy is not available yet."
        case .invalidProxyAddress(let address):
            return "Invalid loopback proxy address: \(address)"
        case .invalidLocalAPIResponse(let message):
            return "Invalid Tailscale LocalAPI response: \(message)"
        case .credentialStore(let message):
            return "Credential store error: \(message)"
        }
    }
}
