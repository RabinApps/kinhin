import KinhinKit
import SwiftUI

/// Shows whether a Keychain item is stored, without revealing its value.
struct SecretStoredStatus: View {
    let item: String
    var refreshToken: Int = 0
    @State private var stored: Bool?

    var body: some View {
        Group {
            if let stored {
                Text(stored ? "stored" : "missing")
                    .typeStyle(.caption)
                    .foregroundStyle(stored ? .green : .red)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
        .task(id: "\(item)#\(refreshToken)") { await check() }
    }

    private func check() async {
        do {
            stored = (try KeychainTaskSecrets().secret(item: item)) != nil
        } catch {
            stored = false
        }
    }
}
