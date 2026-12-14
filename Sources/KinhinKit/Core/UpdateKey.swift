import Foundation

/// The Ed25519 key a release's `checksums.txt.sig` is verified with: base64 of the 32 raw bytes, the same value as
/// the app's `SUPublicEDKey`. `scripts/stamp-version.sh` rewrites this file for a release; empty means unstamped.
enum UpdateKey {
    static let publicKey = ""
}
