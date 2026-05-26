import XCTest
@testable import TailnetKit

final class TailnetConfigurationTests: XCTestCase {
    func testAcceptsValidConfiguration() throws {
        let configuration = TailnetConfiguration(
            nodeName: "SampleApp",
            dataDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("tailscale-state"),
            authentication: .authKey("tskey-auth-example"),
            routePolicy: TailnetRoutePolicy(hosts: ["api.example.ts.net"])
        )

        XCTAssertNoThrow(try configuration.validate())
    }

    func testRejectsEmptyNodeName() throws {
        let configuration = TailnetConfiguration(
            nodeName: " ",
            authentication: .interactive,
            routePolicy: .tailscaleDNS
        )

        XCTAssertThrowsError(try configuration.validate())
    }

    func testRejectsEmptyAuthKey() throws {
        let configuration = TailnetConfiguration(
            nodeName: "SampleApp",
            authentication: .authKey(" "),
            routePolicy: .tailscaleDNS
        )

        XCTAssertThrowsError(try configuration.validate())
    }

    func testPreparesAndClearsStateDirectory() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let configuration = TailnetConfiguration(
            nodeName: "SampleApp",
            dataDirectory: directory,
            authentication: .interactive,
            routePolicy: .tailscaleDNS
        )

        try configuration.prepareStateDirectory()
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))

        try configuration.clearStoredState()
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testAuthStorageUsesStoredAuthKeyAndClearsState() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let credentialStore = InMemoryCredentialStore()
        let storage = TailnetAuthStorage(
            dataDirectory: directory,
            authKeyAccount: "test-auth-key",
            credentialStore: credentialStore
        )

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try storage.saveAuthKey("tskey-auth-example")

        XCTAssertEqual(try storage.storedAuthentication(), .authKey("tskey-auth-example"))

        try storage.clear()

        XCTAssertNil(try credentialStore.loadSecret(account: "test-auth-key"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testAuthStorageCanDropAuthWithoutRemovingNodeState() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let credentialStore = InMemoryCredentialStore()
        let storage = TailnetAuthStorage(
            dataDirectory: directory,
            authKeyAccount: "test-auth-key",
            credentialStore: credentialStore
        )

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try storage.saveAuthKey("tskey-auth-example")
        try storage.clearStoredAuth()

        XCTAssertNil(try credentialStore.loadSecret(account: "test-auth-key"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))

        try storage.clearNodeState()
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }
}

private final class InMemoryCredentialStore: TailnetCredentialStore {
    private var secrets: [String: String] = [:]

    func saveSecret(_ secret: String, account: String) throws {
        secrets[account] = secret
    }

    func loadSecret(account: String) throws -> String? {
        secrets[account]
    }

    func deleteSecret(account: String) throws {
        secrets[account] = nil
    }
}
