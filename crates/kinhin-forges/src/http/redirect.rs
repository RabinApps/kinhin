//! Which redirects a request may follow. Ported from `ForgeHTTP.allowsRedirect` and its `RedirectGuard`.

use kinhin_core::log::Log;
use reqwest::Url;
use reqwest::redirect::Policy;

/// The most redirects one request follows.
const MAX_REDIRECTS: usize = 10;

/// Follows what [`allows`] and hands any other redirect to the caller, who reports it as the HTTP error it is.
pub(super) fn policy(log: Log) -> Policy {
    Policy::custom(move |attempt| {
        let original = attempt.previous().first();
        if !original.is_some_and(|original| allows(original, attempt.url())) {
            let text = "refused a redirect to a different host or port or a downgrade to http";
            log.warn("forge", text);
            attempt.stop()
        } else if attempt.previous().len() > MAX_REDIRECTS {
            attempt.stop()
        } else {
            attempt.follow()
        }
    })
}

/// Whether a request to `from` may go on to `to`: the same host and port, and never from https down to http.
///
/// The credential rides on the request, and not every forge's header is one an HTTP client removes for another host. A
/// redirect to another host, or to another service on the same one, would hand it over. The one change of port allowed is
/// the plain upgrade from `http://host` to `https://host`, where neither names a port.
fn allows(from: &Url, to: &Url) -> bool {
    let same_port = from.port_or_known_default() == to.port_or_known_default();
    let neither_names_a_port = from.port().is_none() && to.port().is_none();
    from.host_str() == to.host_str()
        && (same_port || neither_names_a_port)
        && matches!(
            (from.scheme(), to.scheme()),
            ("https", "https") | ("http", "http" | "https")
        )
}

#[cfg(test)]
mod tests {
    use super::*;

    // ForgeRedirectGuardTests.testAllowsRedirectComparesHostAndPort; ForgeTransportTests, "Redirects"
    #[test]
    fn a_redirect_stays_on_the_same_host_and_port_and_never_downgrades() {
        for (from, to, allowed) in [
            ("https://forge.test/a", "https://forge.test/b", true),
            ("http://127.0.0.1:8080/a", "http://127.0.0.1:8080/b", true),
            ("https://FORGE.test/a", "https://forge.test:443/b", true),
            // Another port is another service.
            ("https://forge.test/a", "https://forge.test:9999/b", false),
            ("http://127.0.0.1:8080/a", "http://127.0.0.1:9999/b", false),
            ("http://127.0.0.1/a", "http://127.0.0.1:9999/b", false),
            ("https://forge.test:8443/a", "https://forge.test/b", false),
            // Another host.
            ("https://forge.test/a", "https://evil.test/b", false),
            ("https://forge.test/a", "https://forge.test.evil.test/b", false),
            ("http://gitea.lan/api", "http://other.lan/api", false),
            // A downgrade.
            ("https://forge.test/a", "http://forge.test/b", false),
            ("https://forge.test/a", "http://forge.test:443/b", false),
            // An upgrade, and one that moves to another port.
            ("http://forge.test/a", "https://forge.test/b", true),
            ("http://127.0.0.1:8080/a", "https://127.0.0.1:8443/b", false),
            ("https://forge.test/a", "ftp://forge.test/b", false),
        ] {
            let [from, to] = [from, to].map(|url| Url::parse(url).unwrap());
            assert_eq!(allows(&from, &to), allowed, "{from} -> {to}");
        }
    }
}
