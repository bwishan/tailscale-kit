import Foundation

public struct TailnetConfiguration: Equatable, Sendable {
    public enum Authentication: Equatable, Sendable {
        case authKey(String)
        case interactive
        case existingStateOnly
    }

    public static let defaultControlURL = URL(string: "https://controlplane.tailscale.com")!

    public var nodeName: String
    public var dataDirectory: URL
    public var controlURL: URL
    public var authentication: Authentication
    public var ephemeral: Bool
    public var routePolicy: TailnetRoutePolicy

    public init(
        nodeName: String,
        dataDirectory: URL = TailnetConfiguration.defaultDataDirectory(appName: "TailnetKit"),
        controlURL: URL = TailnetConfiguration.defaultControlURL,
        authentication: Authentication,
        ephemeral: Bool = false,
        routePolicy: TailnetRoutePolicy
    ) {
        self.nodeName = nodeName
        self.dataDirectory = dataDirectory
        self.controlURL = controlURL
        self.authentication = authentication
        self.ephemeral = ephemeral
        self.routePolicy = routePolicy
    }

    public func validate() throws {
        if nodeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw TailnetError.invalidConfiguration("nodeName must not be empty")
        }

        if !dataDirectory.isFileURL {
            throw TailnetError.invalidConfiguration("dataDirectory must be a file URL")
        }

        guard controlURL.scheme == "https" || controlURL.scheme == "http" else {
            throw TailnetError.invalidConfiguration("controlURL must use http or https")
        }

        if case .authKey(let authKey) = authentication,
           authKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw TailnetError.invalidConfiguration("authKey must not be empty")
        }
    }

    public func prepareStateDirectory(fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
    }

    public func clearStoredState(fileManager: FileManager = .default) throws {
        if fileManager.fileExists(atPath: dataDirectory.path) {
            try fileManager.removeItem(at: dataDirectory)
        }
    }

    public static func defaultDataDirectory(appName: String) -> URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory

        return base
            .appendingPathComponent(appName, isDirectory: true)
            .appendingPathComponent("tailscale-state", isDirectory: true)
    }
}
