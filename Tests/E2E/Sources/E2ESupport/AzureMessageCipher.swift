// Only the macOS-only Azure agent probe uses it.
#if canImport(CommonCrypto)
    import CommonCrypto
    import Foundation
    import Security

    /// How Azure DevOps encrypts a job message: AES-CBC under a session key, which may itself be encrypted for the agent's
    /// RSA key. Mirrors `MessageListener.DecryptMessage` in the agent.
    enum AzureMessageCipher {
        /// The session key, unlocked with `privateKey`. Nil when it was encrypted for another key.
        static func sessionKey(_ value: Data, privateKey: SecKey) -> Data? {
            SecKeyCreateDecryptedData(privateKey, .rsaEncryptionOAEPSHA1, value as CFData, nil) as Data?
        }

        static func decrypt(_ body: Data, key: Data, iv: Data) -> Data? {
            guard iv.count == kCCBlockSizeAES128, [16, 24, 32].contains(key.count) else { return nil }
            var output = Data(count: body.count + kCCBlockSizeAES128)
            let capacity = output.count
            var length = 0
            let status = output.withUnsafeMutableBytes { out in
                body.withUnsafeBytes { input in
                    key.withUnsafeBytes { key in
                        iv.withUnsafeBytes { iv in
                            CCCrypt(
                                CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                                key.baseAddress, key.count, iv.baseAddress, input.baseAddress, input.count,
                                out.baseAddress, capacity, &length)
                        }
                    }
                }
            }
            return status == kCCSuccess ? output.prefix(length) : nil
        }
    }
#endif
