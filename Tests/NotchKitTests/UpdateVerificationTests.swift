import CryptoKit
import Foundation
import Testing
@testable import NotchKit

@Suite("Signed updates")
struct UpdateVerificationTests {
    private let identifier = "com.rectircle.DynamicNotch"

    private func fixture(key: Curve25519.Signing.PrivateKey, image: Data = Data("release".utf8),
                         version: String = "1.3.0", bundle: String = "com.rectircle.DynamicNotch",
                         size: Int? = nil, fileName: String = "DynamicNotch.dmg") throws -> Data {
        let payload = try JSONEncoder().encode(UpdateManifest(version: version, bundleIdentifier: bundle,
            fileName: fileName, size: size ?? image.count,
            sha256: SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()))
        return try JSONEncoder().encode(SignedUpdateManifest(payload: payload, signature: key.signature(for: payload)))
    }

    @Test func acceptsAuthenticRelease() throws {
        let key = Curve25519.Signing.PrivateKey()
        let image = Data("release".utf8)
        let manifest = try UpdateVerification.manifest(fixture(key: key),
            publicKey: key.publicKey.rawRepresentation.base64EncodedString(),
            version: #require(SemanticVersion("1.3.0")), bundleIdentifier: identifier)
        try UpdateVerification.verify(image, manifest: manifest)
        #expect(throws: (any Error).self) {
            try UpdateVerification.verify(Data("tampered".utf8), manifest: manifest)
        }
        #expect(throws: (any Error).self) {
            try UpdateVerification.verify(Data("Release".utf8), manifest: manifest)
        }
    }

    @Test func rejectsWrongKeysAndMissingSignatures() throws {
        let key = Curve25519.Signing.PrivateKey()
        let data = try fixture(key: key)
        let version = try #require(SemanticVersion("1.3.0"))
        for publicKey in ["", "invalid", Curve25519.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()] {
            #expect(throws: (any Error).self) {
                try UpdateVerification.manifest(data, publicKey: publicKey, version: version, bundleIdentifier: identifier)
            }
        }
        let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
        for invalid in [Data("{}".utf8), Data("checksum".utf8),
                        try JSONEncoder().encode(SignedUpdateManifest(payload: Data("changed".utf8), signature: Data(repeating: 0, count: 64)))] {
            #expect(throws: (any Error).self) {
                try UpdateVerification.manifest(invalid, publicKey: publicKey, version: version, bundleIdentifier: identifier)
            }
        }
    }

    @Test func rejectsReplayAndWrongProduct() throws {
        let key = Curve25519.Signing.PrivateKey()
        let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
        let version = try #require(SemanticVersion("1.3.0"))
        for data in [try fixture(key: key, version: "1.2.0"),
                     try fixture(key: key, bundle: "com.attacker.app"),
                     try fixture(key: key, size: 0),
                     try fixture(key: key, fileName: "Other.dmg")] {
            #expect(throws: (any Error).self) {
                try UpdateVerification.manifest(data, publicKey: publicKey, version: version, bundleIdentifier: identifier)
            }
        }
    }

    @Test func rejectsPayloadChangedAfterSigning() throws {
        let key = Curve25519.Signing.PrivateKey()
        let envelope = try JSONDecoder().decode(SignedUpdateManifest.self, from: fixture(key: key))
        var altered = envelope.payload
        altered.append(0x20)
        let data = try JSONEncoder().encode(SignedUpdateManifest(payload: altered, signature: envelope.signature))
        #expect(throws: (any Error).self) {
            try UpdateVerification.manifest(data, publicKey: key.publicKey.rawRepresentation.base64EncodedString(),
                version: #require(SemanticVersion("1.3.0")), bundleIdentifier: identifier)
        }
    }
}

@Suite("Update key")
struct UpdateKeyTests {
    @Test func onlyARealKeyAllowsInstalling() {
        #expect(!Updater.isUsableKey(nil))
        #expect(!Updater.isUsableKey(""))
        #expect(!Updater.isUsableKey("__UPDATE_PUBLIC_KEY__"))
        #expect(Updater.isUsableKey(Data(repeating: 7, count: 32).base64EncodedString()))
    }

    @Test func installsInPlaceOnlyWithAKeyAndASignedRelease() throws {
        let key = Data(repeating: 7, count: 32).base64EncodedString()
        let app = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Dynamic Ledge.app")
        let page = try #require(URL(string: "https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v9.0.0"))
        let image = try #require(URL(string: "https://github.com/shandilyaswagat/dynamic_ledge/releases/download/v9.0.0/DynamicNotch.dmg"))
        var release = ReleaseInfo(version: try #require(SemanticVersion("9.0.0")), diskImage: image, checksum: nil,
                                  signedManifest: image.deletingLastPathComponent().appendingPathComponent("DynamicNotch.update.json"),
                                  page: page)
        #expect(Updater.canInstallInPlace(release, app: app, key: key))
        #expect(!Updater.canInstallInPlace(release, app: app, key: ""), "a build without a key can only download")
        release.signedManifest = nil
        #expect(!Updater.canInstallInPlace(release, app: app, key: key), "an unsigned release can only download")
    }
}

@Suite("Automatic update decisions")
struct AutomaticUpdateDecisionTests {
    @Test func installsOnlyVerifiedBackgroundUpdatesWhenEnabled() {
        #expect(Updater.shouldInstallAutomatically(enabled: true, userInitiated: false, canInstall: true))
        #expect(!Updater.shouldInstallAutomatically(enabled: false, userInitiated: false, canInstall: true))
        #expect(!Updater.shouldInstallAutomatically(enabled: true, userInitiated: true, canInstall: true))
        #expect(!Updater.shouldInstallAutomatically(enabled: true, userInitiated: false, canInstall: true, isBusy: true),
                "waits while something would be cut off")
        #expect(!Updater.shouldInstallAutomatically(enabled: true, userInitiated: false, canInstall: false))
    }
}

@Suite("Update swap")
struct UpdateSwapTests {
    /// Runs the swap script on a folder holding Peeko.app ("old") and New.app ("new").
    private func swap(_ prepare: (URL) throws -> Void = { _ in }) throws -> (installed: String?, leftover: Bool) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let app = folder.appendingPathComponent("Peeko.app"), staged = folder.appendingPathComponent("New.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: true)
        try "old".write(to: app.appendingPathComponent("v"), atomically: true, encoding: .utf8)
        try "new".write(to: staged.appendingPathComponent("v"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("work"), withIntermediateDirectories: true)
        try prepare(folder)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: folder)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", Updater.swapScript, "sh", "999999", app.path, staged.path, "/usr/bin/true", folder.appendingPathComponent("work").path]
        try process.run()
        process.waitUntilExit()
        return (try? String(contentsOf: app.appendingPathComponent("v"), encoding: .utf8),
                FileManager.default.fileExists(atPath: app.path + ".old") || (try? String(contentsOf: app.appendingPathComponent("v"), encoding: .utf8)) == "new"
                    && FileManager.default.fileExists(atPath: folder.appendingPathComponent("work").path))
    }

    @Test func installsTheNewCopy() throws {
        let result = try swap()
        #expect(result.installed == "new")
        #expect(!result.leftover)
    }

    @Test func keepsTheOldCopyWhenTheNewOneIsMissing() throws {
        let result = try swap { try FileManager.default.removeItem(at: $0.appendingPathComponent("New.app")) }
        #expect(result.installed == "old")
    }

    @Test func keepsTheOldCopyWhenItCantBeMoved() throws {
        // A folder that can't be written to: the first step fails, and the app must survive it.
        let result = try swap { try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: $0.path) }
        #expect(result.installed == "old")
    }
}
