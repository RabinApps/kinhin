import Foundation

/// The files in which common tools keep a sign-in, and how to tell one that holds it from one that only has settings.
struct RecipeCredentialFile {
    let kind: String
    private let pattern: NSRegularExpression

    func holdsCredential(_ text: String) -> Bool {
        pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// The rule for a file called `name` in a folder called `parent`, both in lowercase.
    static func named(_ name: String, in parent: String) -> RecipeCredentialFile? {
        files[name] ?? files["\(parent)/\(name)"]
    }

    /// `value`: a value that isn't a reference to a variable, which is how these files are kept free of secrets.
    private static let value = #"["']?(?!\$|%|<|["'\s])"#

    private static let files: [String: RecipeCredentialFile] = {
        var files: [String: RecipeCredentialFile] = [:]
        func add(_ names: [String], _ kind: String, _ pattern: String) {
            let file = RecipeCredentialFile(kind: kind, pattern: RecipeSecretScan.regex("(?im)" + pattern))
            for name in names { files[name] = file }
        }
        add(
            ["id_rsa", "id_dsa", "id_ecdsa", "id_ed25519", "id_ecdsa_sk", "id_ed25519_sk"], "an SSH private key",
            "PRIVATE KEY")
        add(
            [".npmrc", "npmrc", ".yarnrc", ".yarnrc.yml", ".pnpmrc"], "a sign-in to a package registry",
            #"(?:_authToken|_auth|_password|npmAuthToken|npmAuthIdent)["']?\s*[=:]\s*"# + value)
        add([".netrc", "_netrc"], "a saved password", #"\bpassword\s+"# + value)
        add(
            [".docker/config.json", ".dockercfg", "containers/auth.json"], "a sign-in to an image registry",
            #""(?:auth|identitytoken|registrytoken|password)"\s*:\s*"[^"]"#)
        add([".git-credentials", "git/credentials"], "a saved Git sign-in", #"://[^/\s]*:[^/\s]+@"#)
        add(
            [".aws/credentials", ".aws/config"], "an AWS key",
            #"^\s*aws_(?:secret_access_key|session_token)\s*=\s*"# + value)
        add(
            [".kube/config"], "a sign-in to a Kubernetes cluster",
            #"^\s*(?:client-key-data|token|password)\s*:\s*"# + value)
        add(["gh/hosts.yml"], "a sign-in to GitHub", #"oauth_token\s*:\s*"# + value)
        add(["glab-cli/config.yml"], "a sign-in to GitLab", #"^\s*token\s*:\s*"# + value)
        add([".pypirc"], "a sign-in to PyPI", #"^\s*password\s*[=:]\s*"# + value)
        add(
            [".cargo/credentials", ".cargo/credentials.toml"], "a sign-in to crates.io", #"^\s*token\s*=\s*"# + value)
        add([".gem/credentials"], "a sign-in to RubyGems", #"api_key\s*:\s*"# + value)
        add(["credentials.tfrc.json"], "a sign-in to Terraform", #""token"\s*:\s*"[^"]"#)
        return files
    }()
}
