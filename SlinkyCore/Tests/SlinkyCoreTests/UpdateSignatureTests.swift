import CryptoKit
import Foundation
import Testing
@testable import SlinkyCoreVault

/// The updater must refuse anything our update key didn't sign.
@Suite struct UpdateSignatureTests {
    let key = Curve25519.Signing.PrivateKey()
    let download = Data("a zip".utf8)
    var publicKey: String { key.publicKey.rawRepresentation.base64EncodedString() }

    /// Same format as scripts/update-key.swift writes.
    func sign(_ data: Data, with key: Curve25519.Signing.PrivateKey) throws -> Data {
        Data((try key.signature(for: data).base64EncodedString() + "\n").utf8)
    }

    @Test func acceptsADownloadSignedWithTheKey() throws {
        #expect(UpdateSignature.isValid(try sign(download, with: key), for: download, publicKey: publicKey))
    }

    @Test func refusesAChangedDownload() throws {
        #expect(!UpdateSignature.isValid(try sign(download, with: key), for: download + [0], publicKey: publicKey))
    }

    @Test func refusesAnotherKeyAndJunk() throws {
        #expect(!UpdateSignature.isValid(try sign(download, with: .init()), for: download, publicKey: publicKey))
        #expect(!UpdateSignature.isValid(try sign(download, with: .init()), for: download))
        #expect(!UpdateSignature.isValid(Data(), for: download, publicKey: publicKey))
        #expect(!UpdateSignature.isValid(Data("Not Found".utf8), for: download, publicKey: publicKey))
    }

    @Test func theShippedKeyIsUsable() throws {
        let raw = try #require(Data(base64Encoded: UpdateSignature.publicKey))
        #expect(raw.count == 32)
        #expect(throws: Never.self) { try Curve25519.Signing.PublicKey(rawRepresentation: raw) }
    }
}
