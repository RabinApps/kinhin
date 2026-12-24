//! Where the credentials of a scale set may go. GitHub names two addresses in its answers, that of the Actions service and
//! that of the message queue, and each gets a bearer token. A bad answer must not send one elsewhere. Ported from
//! `GitHubScaleSetEndpointPolicy.swift`.

use reqwest::Url;

use super::super::GitHubCredentials;
use super::error::ScaleSetError;

/// The hosts, with everything below them, that serve the Actions of github.com.
const GITHUB_HOSTS: [&str; 2] = ["actions.githubusercontent.com", "github.com"];
/// Where the scale sets are, below the address of the Actions service.
const RUNTIME: &str = "/_apis/runtime";
/// The version of the API that GitHub's own client asks for.
const API_VERSION: (&str, &str) = ("api-version", "6.0-preview");

/// Reads the `address` of the Actions service. On an Enterprise Server that names another host than its own, only the path
/// counts: the token stays on the server that the account names.
pub(super) fn service(address: &str, credentials: &GitHubCredentials) -> Result<Url, ScaleSetError> {
    let refused = || ScaleSetError::Service("the address of the Actions service is not one of GitHub's".to_owned());
    let url = Url::parse(address).map_err(|_| refused())?;
    if is_trusted(&url, credentials) {
        return Ok(url);
    }
    if !credentials.is_enterprise() || !is_plain(&url) {
        return Err(refused());
    }
    let mut own = credentials.api.clone();
    own.set_path(url.path());
    own.set_query(url.query());
    Ok(own)
}

/// Reads the `address` of a message queue.
pub(super) fn queue(address: &str, credentials: &GitHubCredentials) -> Result<Url, ScaleSetError> {
    let url = Url::parse(address).ok().filter(|url| is_trusted(url, credentials));
    url.ok_or_else(|| ScaleSetError::Service("message queue URL is not a GitHub Actions endpoint".to_owned()))
}

/// Https on the usual port of a host that has a name, and nobody's user name.
fn is_plain(url: &Url) -> bool {
    url.scheme() == "https" && url.port().is_none() && url.domain().is_some() && has_no_user(url)
}

fn has_no_user(url: &Url) -> bool {
    url.username().is_empty() && url.password().is_none()
}

fn is_trusted(url: &Url, credentials: &GitHubCredentials) -> bool {
    // The account's own token goes there already, whatever its scheme and port.
    let own = [credentials.api.origin(), credentials.root.origin()];
    if own.contains(&url.origin()) {
        return has_no_user(url);
    }
    let host = url.domain().unwrap_or_default();
    let mut roots = GITHUB_HOSTS.into_iter().chain(credentials.root.domain());
    is_plain(url)
        && roots.any(|root| {
            let below = host.strip_suffix(root);
            below.is_some_and(|below| below.is_empty() || below.ends_with('.'))
        })
}

/// The address of `path`, which begins with a slash, among the scale sets of the Actions service at `service`.
pub(super) fn runtime(service: &Url, path: &str, query: &[(&str, &str)]) -> Url {
    let mut url = service.clone();
    let base = service.path().trim_end_matches('/');
    let base = base.strip_suffix(RUNTIME).unwrap_or(base);
    url.set_path(&format!("{base}{RUNTIME}{path}"));
    let names_version = service.query_pairs().any(|(name, _)| name == API_VERSION.0);
    let version = (!names_version).then_some(API_VERSION);
    url.query_pairs_mut().extend_pairs(query).extend_pairs(version);
    url
}

/// The address to ask a `queue` for what comes after the message `last`.
pub(super) fn next_message(queue: &Url, last: Option<i64>) -> Url {
    let Some(last) = last else {
        return queue.clone();
    };
    let mut url = queue.clone();
    let others = queue.query_pairs().filter(|(name, _)| name != "lastMessageId");
    url.query_pairs_mut()
        .clear()
        .extend_pairs(others)
        .append_pair("lastMessageId", &last.to_string());
    url
}

/// The address of one message in a `queue`.
pub(super) fn message(queue: &Url, id: i64) -> Url {
    let mut url = queue.clone();
    url.set_path(&format!("{}/{id}", queue.path().trim_end_matches('/')));
    url
}

/// The number of a session. The server makes it, and it becomes part of a path, so it has nothing in it that would change
/// the rest of that.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct SessionId(String);

impl SessionId {
    pub(super) fn new(id: String) -> Option<Self> {
        let is_safe = |byte: u8| byte.is_ascii_alphanumeric() || b"-_".contains(&byte);
        (!id.is_empty() && id.bytes().all(is_safe)).then_some(Self(id))
    }

    pub(super) fn as_str(&self) -> &str {
        &self.0
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::redact::LogRedactor;
    use kinhin_domain::Secret;

    use super::*;

    fn at(instance: Option<&str>) -> GitHubCredentials {
        let redactor = LogRedactor::new().unwrap();
        GitHubCredentials::new(Secret::new("t".to_owned()), "acme", instance, false, &redactor).unwrap()
    }

    const ENTERPRISE: &str = "https://github.example.com:8443";
    const PIPELINES: &str = "https://pipelines.actions.githubusercontent.com/abc/";

    // GitHubScaleSetEndpointPolicyTests; GitHubScaleSetHostileTests
    #[test]
    fn a_queue_is_on_github_or_the_instance() {
        for (instance, address, is_good) in [
            (None, PIPELINES, true),
            (
                None,
                "https://broker.actions.githubusercontent.com:443/message?x=1",
                true,
            ),
            (None, "https://github.com/q", true),
            (None, "https://github.example.com/q", false),
            (None, "https://evilgithub.com/q", false),
            (None, "https://github.com.evil.example/q", false),
            (None, "https://github.com:8443/q", false),
            (None, "http://github.com/q", false),
            (None, "https://me@github.com/q", false),
            (None, "https://:pw@pipelines.actions.githubusercontent.com/q", false),
            (None, "https://140.82.112.3/q", false),
            (None, "https://0x8c527003/q", false),
            (None, "https://[::1]/q", false),
            (None, "no address", false),
            (Some(ENTERPRISE), "https://github.example.com:8443/q", true),
            (Some(ENTERPRISE), "https://me@github.example.com:8443/q", false),
            (Some(ENTERPRISE), "https://queue.github.example.com/q", true),
            (Some("https://octo.ghe.com"), "https://pipelines.octo.ghe.com/q", true),
            (Some("https://octo.ghe.com"), "https://pipelines.other.ghe.com/q", false),
        ] {
            assert_eq!(queue(address, &at(instance)).is_ok(), is_good, "{address}");
        }
    }

    #[test]
    fn an_enterprise_server_keeps_its_token() {
        for (instance, address, expected) in [
            (None, PIPELINES, Some(PIPELINES)),
            (None, "https://evil.example/abc", None),
            (None, "no address", None),
            (
                Some(ENTERPRISE),
                "https://github.example.com:8443/_services/x",
                Some("https://github.example.com:8443/_services/x"),
            ),
            (
                Some(ENTERPRISE),
                "https://inner.lan/_services/x?a=1",
                Some("https://github.example.com:8443/_services/x?a=1"),
            ),
            (Some(ENTERPRISE), "http://inner.lan/_services/x", None),
        ] {
            let url = service(address, &at(instance)).ok();
            assert_eq!(url.as_ref().map(Url::as_str), expected, "{address}");
        }
    }

    // GitHubScaleSetClientTests, the composed address
    #[test]
    fn a_path_goes_below_that_of_the_service() {
        let version = "api-version=6.0-preview";
        for (service, expected) in [
            (
                "https://github.com/abc/",
                format!("https://github.com/abc/_apis/runtime/x?name=a+b&{version}"),
            ),
            (
                "https://github.com",
                format!("https://github.com/_apis/runtime/x?name=a+b&{version}"),
            ),
            (
                "https://github.com/a/_apis/runtime/?k=v",
                format!("https://github.com/a/_apis/runtime/x?k=v&name=a+b&{version}"),
            ),
            (
                "https://github.com/?api-version=7",
                "https://github.com/_apis/runtime/x?api-version=7&name=a+b".to_owned(),
            ),
        ] {
            let url = runtime(&Url::parse(service).unwrap(), "/x", &[("name", "a b")]);
            assert_eq!(url.as_str(), expected);
        }
    }

    #[test]
    fn a_message_is_named_in_the_query_or_the_path() {
        let queue = Url::parse("https://github.com/q/?s=1&lastMessageId=3").unwrap();
        assert_eq!(next_message(&queue, None), queue);
        assert_eq!(
            next_message(&queue, Some(4)).as_str(),
            "https://github.com/q/?s=1&lastMessageId=4"
        );
        assert_eq!(
            message(&queue, 4).as_str(),
            "https://github.com/q/4?s=1&lastMessageId=3"
        );
    }

    #[test]
    fn a_session_id_is_one_part_of_a_path() {
        let id = "0f1c2d3e-aaaa_B";
        assert_eq!(SessionId::new(id.to_owned()).unwrap().as_str(), id);
        for bad in ["", "..", "a/b", "a?b", "ä"] {
            assert_eq!(SessionId::new(bad.to_owned()), None, "{bad}");
        }
    }
}
