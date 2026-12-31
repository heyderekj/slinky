import CryptoKit
import Foundation

/// Decides whether a downloaded update came from Slinky's developer.
public enum UpdateSignature {

    /// The public half of Slinky's update key. `release.sh` signs each zip with the private half, which
    /// never leaves the developer's Mac. Changing this strands installed copies: they'd refuse the
    /// next update. See `scripts/update-key.swift`.
    public static let publicKey = "LKrq5z5PoWXapXxeXBrZ72jDM4pcCHdOH6LKVAhNdGw="

    /// `signature` is the text of the release's `.zip.sig`: a base64 Ed25519 signature of the zip.
    public static func isValid(_ signature: Data, for download: Data, publicKey: String = publicKey) -> Bool {
        guard let rawKey = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: rawKey),
              let text = String(data: signature, encoding: .utf8),
              let rawSignature = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return false }
        return key.isValidSignature(rawSignature, for: download)
    }
}
