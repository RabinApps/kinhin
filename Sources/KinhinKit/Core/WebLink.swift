import Foundation

/// A link from outside kinhin (a forge's answer, an instance URL), before it is handed to the system to open: the
/// system runs whatever app claims the scheme, so a `file:` or custom-scheme address must never reach it.
public enum WebLink {
    /// `raw` as a URL when it is an http or https address with a host, else nil.
    public static func openable(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
            scheme == "https" || scheme == "http", url.host?.isEmpty == false
        else { return nil }
        return url
    }
}
