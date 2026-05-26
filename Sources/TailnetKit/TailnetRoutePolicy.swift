import Foundation

public struct TailnetRoutePolicy: Equatable, Sendable {
    public enum Rule: Equatable, Sendable {
        case exactHost(String)
        case domainSuffix(String)
    }

    public static let none = TailnetRoutePolicy(rules: [])
    public static let all = TailnetRoutePolicy(routeEverything: true, rules: [])
    public static let tailscaleDNS = TailnetRoutePolicy(hosts: [], suffixes: ["ts.net"])

    public let routeEverything: Bool
    public let rules: [Rule]

    public init(routeEverything: Bool = false, rules: [Rule]) {
        self.routeEverything = routeEverything
        self.rules = rules.map(Self.normalizedRule)
    }

    public init(hosts: [String] = [], suffixes: [String] = []) {
        self.routeEverything = false
        self.rules = hosts.map { .exactHost(Self.normalizedHost($0)) }
            + suffixes.map { .domainSuffix(Self.normalizedSuffix($0)) }
    }

    public func shouldRoute(_ url: URL) -> Bool {
        guard let host = url.host else {
            return false
        }
        return shouldRoute(host: host)
    }

    public func shouldRoute(host rawHost: String) -> Bool {
        if routeEverything {
            return true
        }

        let host = Self.normalizedHost(rawHost)
        return rules.contains { rule in
            switch rule {
            case .exactHost(let allowedHost):
                return host == allowedHost
            case .domainSuffix(let suffix):
                return host == suffix || host.hasSuffix(".\(suffix)")
            }
        }
    }

    private static func normalizedRule(_ rule: Rule) -> Rule {
        switch rule {
        case .exactHost(let host):
            return .exactHost(normalizedHost(host))
        case .domainSuffix(let suffix):
            return .domainSuffix(normalizedSuffix(suffix))
        }
    }

    private static func normalizedHost(_ host: String) -> String {
        host
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
    }

    private static func normalizedSuffix(_ suffix: String) -> String {
        normalizedHost(suffix)
    }
}
