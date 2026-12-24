//! The address of a server the user hosts. Ported from `ForgeInstanceURL.swift` and `ForgeHTTP.permitsScheme`.

use reqwest::Url;

/// Reads `text` as a base that paths are added to and the token is sent to: `https://host`, with a port if need be and
/// nothing else. Plain http, over which the token travels readable, only to this machine or when `allow_insecure_http`.
///
/// `None` for anything else: a user name, a path, a query or a fragment would end up in every request or be lost from it.
pub(crate) fn server_root(text: &str, allow_insecure_http: bool) -> Option<Url> {
    let (_, rest) = text.split_once("://")?;
    let has_path = rest.strip_suffix('/').unwrap_or(rest).contains('/');
    server_base(text, allow_insecure_http).filter(|_| !has_path)
}

/// The same for a server that may also be below a path, as in `https://example.com/gitlab/`. The path keeps no slash at
/// its end, except when it is nothing else.
pub(crate) fn server_base(text: &str, allow_insecure_http: bool) -> Option<Url> {
    let (scheme, address) = text.split_once("://")?;
    // The parser is lenient: it takes a backslash for a slash and drops line breaks.
    let is_stray = |c: char| "\\?#@".contains(c) || c.is_whitespace() || c.is_control();
    let is_plain = !scheme.contains('/') && !text.contains(is_stray) && !address.starts_with('/');
    let mut url = Url::parse(text).ok().filter(|_| is_plain)?;
    let is_permitted = match url.scheme() {
        "https" => true,
        "http" => allow_insecure_http || url.host_str().is_some_and(is_loopback),
        _ => false,
    };
    let path = url.path().trim_end_matches('/').to_owned();
    url.set_path(&path);
    is_permitted.then_some(url)
}

/// Whether `host`, in lower case, never leaves this machine.
fn is_loopback(host: &str) -> bool {
    ["localhost", "127.0.0.1", "[::1]"].contains(&host) || host.ends_with(".localhost")
}

#[cfg(test)]
mod tests {
    use super::*;

    // ForgeTests.testGiteaCredentialsValidateInstance; ForgeTransportTests, "Scheme rule";
    // HostileForgeInputTests.testValidInstanceURLsStillPass
    #[test]
    fn a_server_is_reached_over_https_or_on_this_machine() {
        for good in [
            "https://git.example.com",
            "https://git.example.com/",
            "https://git.example.com:8443",
            "HTTPS://Git.Example.com",
            "http://localhost:3000",
            "http://LOCALHOST",
            "http://127.0.0.1:3000",
            "http://[::1]:3000",
            "http://ci.localhost",
        ] {
            assert!(server_root(good, false).is_some(), "{good}");
        }
        for plain in [
            "http://gitea.lan:3000",
            "http://192.168.8.8:3000",
            "http://localhost.evil.example",
        ] {
            assert_eq!(server_root(plain, false), None, "{plain}");
            assert!(server_root(plain, true).is_some(), "{plain}");
        }
    }

    // HostileForgeInputTests.testInstanceURLsWithUserinfoQueryOrFragmentAreRejectedByEveryForge;
    // ForgeTransportTests.testOtherSchemesAreNeverPermitted
    #[test]
    fn anything_but_a_plain_base_is_refused() {
        for bad in [
            "",
            "git.example.com",
            "https:git.example.com",
            "https://",
            "https:///git.example.com",
            "https://git.example.com:99999",
            "https://git.example.com/api",
            "https://git.example.com//",
            "https://user:pw@git.example.com",
            "https://user@git.example.com",
            "https://@git.example.com",
            "https://git.example.com?x=1",
            "https://git.example.com?",
            "https://git.example.com/#frag",
            "https://git.example.com#",
            "https://git.example.com\\api",
            " https://git.example.com",
            "https://git.exa\nmple.com",
            "ftp://host",
            "file:///etc/passwd",
            "ssh://host",
        ] {
            assert_eq!(server_root(bad, true), None, "{bad:?}");
        }
    }

    // GitLabClientTests.testURLsEncodeNestedPathsAndKeepRelativeRoots
    #[test]
    fn a_base_may_have_a_path_and_nothing_else() {
        for (good, base) in [
            ("https://git.example.com", "https://git.example.com/"),
            ("https://example.com/gitlab//", "https://example.com/gitlab"),
            ("https://example.com:8443/a/b", "https://example.com:8443/a/b"),
        ] {
            assert_eq!(server_base(good, false).unwrap().as_str(), base);
        }
        for bad in [
            "http://example.com/gitlab",
            "https:///example.com",
            "https://user@example.com/gitlab",
            "https://example.com/gitlab?x=1",
            "https://example.com/gitlab#x",
            "https://example.com/git lab",
        ] {
            assert_eq!(server_base(bad, false), None, "{bad}");
        }
    }
}
