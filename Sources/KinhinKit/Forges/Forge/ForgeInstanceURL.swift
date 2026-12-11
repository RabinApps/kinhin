import Foundation

/// Shape rules shared by every forge's `validate(instance:)`. An instance URL is a base the client
/// appends paths to and sends the token to: credentials in it, a query or a fragment would be spliced
/// into (or silently dropped from) every request, so none of them is an instance.
enum ForgeInstanceURL {
    /// True when `url` has no userinfo, query or fragment.
    static func isPlainBase(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return components.user == nil && components.password == nil && components.query == nil
            && components.fragment == nil
    }
}
