import Foundation

public struct TailnetLoopbackProxy: Equatable, Sendable {
    public let host: String
    public let port: Int
    public let username: String
    public let proxyCredential: String
    public let localAPICredential: String

    public init(
        host: String,
        port: Int,
        username: String = "tsnet",
        proxyCredential: String,
        localAPICredential: String
    ) {
        self.host = host
        self.port = port
        self.username = username
        self.proxyCredential = proxyCredential
        self.localAPICredential = localAPICredential
    }

    public init(
        address: String,
        username: String = "tsnet",
        proxyCredential: String,
        localAPICredential: String
    ) throws {
        let endpoint = try Self.parse(address: address)
        self.init(
            host: endpoint.host,
            port: endpoint.port,
            username: username,
            proxyCredential: proxyCredential,
            localAPICredential: localAPICredential
        )
    }

    public var address: String {
        "\(formattedHost):\(port)"
    }

    public var localAPIStatusURL: URL {
        localAPIURL(endpoint: "status")
    }

    public func localAPIURL(endpoint: String) -> URL {
        URL(string: "http://\(address)/localapi/v0/\(endpoint)")!
    }

    public var connectionProxyDictionary: [AnyHashable: Any] {
        [
            "SOCKSEnable": 1,
            "SOCKSProxy": host,
            "SOCKSPort": port,
            "SOCKSUser": username,
            "SOCKSPassword": proxyCredential
        ]
    }

    private static func parse(address: String) throws -> (host: String, port: Int) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let colon = trimmed.lastIndex(of: ":") else {
            throw TailnetError.invalidProxyAddress(address)
        }

        var host = String(trimmed[..<colon])
        let portString = String(trimmed[trimmed.index(after: colon)...])

        if host.hasPrefix("[") && host.hasSuffix("]") {
            host.removeFirst()
            host.removeLast()
        }

        guard !host.isEmpty, let port = Int(portString), (1...65535).contains(port) else {
            throw TailnetError.invalidProxyAddress(address)
        }

        return (host, port)
    }

    private var formattedHost: String {
        host.contains(":") ? "[\(host)]" : host
    }
}
