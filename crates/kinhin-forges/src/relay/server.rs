//! The Relay server of an account, and who this machine is there. `RelayCredentials` in `RelayModels.swift`.

use std::net::IpAddr;

use kinhin_domain::{RedactedText, Redactor, Secret};
use reqwest::Url;

use super::error::RelayError;
use crate::http::address::server_root;

/// The hosted Relay, for an account that names no server.
pub(super) const DEFAULT_SERVER: &str = "https://relay.kinhin.dev";
/// The most characters of a machine id.
const MAX_ID: usize = 128;

/// The address of a Relay server: https, or plain http to this machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RelayServer(Url);

impl RelayServer {
    /// Reads the account's `instance`; without one it is the hosted Relay. `allow_insecure_http` permits plain http to
    /// another machine. Unlike Swift, which drops it, a path is refused, as for the other forges.
    ///
    /// # Errors
    /// [`RelayError::BadServer`] when the token must not go there.
    pub fn new(instance: Option<&str>, allow_insecure_http: bool, redactor: &dyn Redactor) -> Result<Self, RelayError> {
        let text = instance.unwrap_or(DEFAULT_SERVER);
        let url = server_root(text, allow_insecure_http);
        url.map(Self)
            .ok_or_else(|| RelayError::BadServer(RedactedText::new(text, redactor)))
    }

    /// The address as an account stores it, without a slash at the end.
    #[must_use]
    pub fn origin(&self) -> &str {
        self.0.as_str().trim_end_matches('/')
    }

    /// The host of the address.
    #[must_use]
    pub fn host(&self) -> &str {
        self.0.host_str().unwrap_or_default()
    }

    /// Whether it is the hosted Relay, which an account does not have to name.
    #[must_use]
    pub fn is_hosted(&self) -> bool {
        self.origin() == DEFAULT_SERVER
    }

    pub(super) fn at(&self, path: &str) -> Url {
        let mut url = self.0.clone();
        url.set_path(path);
        url
    }
}

/// Whether the token of a runner may go to `address`, a Gitea or GitLab server: over https, or over plain http to this
/// machine or a private network, where a server of one's own often has no certificate.
pub(super) fn is_forge_server(address: &str) -> bool {
    let Ok(url) = Url::parse(address) else {
        return false;
    };
    let is_plain = url.username().is_empty() && url.password().is_none() && url.query().is_none();
    let host = url.host_str().unwrap_or_default();
    let is_safe = match url.scheme() {
        "https" => true,
        "http" => is_private(host),
        _ => false,
    };
    is_safe && is_plain && url.fragment().is_none()
}

fn is_private(host: &str) -> bool {
    match host.trim_matches(['[', ']']).parse() {
        Ok(IpAddr::V4(address)) => address.is_loopback() || address.is_private(),
        Ok(IpAddr::V6(address)) => address.is_loopback() || address.is_unique_local(),
        Err(_) => {
            let name = host.trim_end_matches('.');
            let private = [".localhost", ".local", ".internal", ".home.arpa", ".lan"];
            !name.contains('.') || private.iter().any(|end| name.ends_with(end))
        }
    }
}

/// One machine of a Relay server.
#[derive(Clone, Debug)]
pub struct RelayCredentials {
    pub(super) server: RelayServer,
    pub(super) machine_id: String,
    pub(super) token: Secret<String>,
}

impl RelayCredentials {
    /// The machine `machine_id`, which is the account's `scope`, with its token.
    ///
    /// # Errors
    /// [`RelayError::BadMachineId`] when no server gives out such an id.
    pub fn new(server: RelayServer, machine_id: &str, token: Secret<String>) -> Result<Self, RelayError> {
        if !is_machine_id(machine_id) {
            return Err(RelayError::BadMachineId(machine_id.to_owned()));
        }
        Ok(Self {
            server,
            machine_id: machine_id.to_owned(),
            token,
        })
    }

    /// The server.
    #[must_use]
    pub const fn server(&self) -> &RelayServer {
        &self.server
    }

    /// The id of the machine there.
    #[must_use]
    pub fn machine_id(&self) -> &str {
        &self.machine_id
    }

    /// Its token.
    #[must_use]
    pub const fn token(&self) -> &Secret<String> {
        &self.token
    }
}

pub(super) fn is_machine_id(id: &str) -> bool {
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || b"-_.".contains(&byte);
    (1..=MAX_ID).contains(&id.len()) && id.bytes().all(is_plain)
}

#[cfg(test)]
mod tests {
    use super::*;

    struct MaskToken;

    impl Redactor for MaskToken {
        fn redact(&self, text: &str) -> String {
            text.replace("t0ken", "[REDACTED]")
        }
    }

    #[test]
    fn the_token_goes_over_https_or_stays_on_this_machine() {
        for (instance, insecure, origin) in [
            (None, false, "https://relay.kinhin.dev"),
            (Some("https://Relay.example.com/"), false, "https://relay.example.com"),
            (Some("http://localhost:3000"), false, "http://localhost:3000"),
            (Some("http://relay.lan"), true, "http://relay.lan"),
        ] {
            let server = RelayServer::new(instance, insecure, &MaskToken).unwrap();
            assert_eq!(server.origin(), origin);
            assert_eq!(server.is_hosted(), instance.is_none());
            assert!(origin.contains(server.host()), "{origin}");
        }
        for bad in ["http://relay.lan", "relay.example.com", "https://relay.example.com/x"] {
            assert!(RelayServer::new(Some(bad), false, &MaskToken).is_err(), "{bad}");
        }
        let error = RelayServer::new(Some("https://t0ken@h"), false, &MaskToken).unwrap_err();
        assert!(
            error.to_string().starts_with("'https://[REDACTED]@h' is not"),
            "{error}"
        );
    }

    #[test]
    fn the_token_of_a_runner_stays_off_public_networks() {
        for good in [
            "https://git.example.com/sub",
            "http://127.0.0.1:8929",
            "http://10.0.0.5",
            "http://[::1]:3000",
            "http://[fd00::5]",
            "http://gitlab",
            "http://git.lan.",
        ] {
            assert!(is_forge_server(good), "{good}");
        }
        for bad in [
            "git.example.com",
            "ftp://10.0.0.5",
            "http://git.example.com",
            "http://8.8.8.8",
            "http://[2001:db8::1]",
            "https://me@git.example.com",
            "https://:secret@git.example.com",
            "https://git.example.com?a=b",
            "https://git.example.com#a",
        ] {
            assert!(!is_forge_server(bad), "{bad}");
        }
    }

    #[test]
    fn a_machine_id_is_one_plain_word() {
        let long = "a".repeat(129);
        for (id, is_good) in [
            ("m-1", true),
            ("AZ_09.x", true),
            (&long[1..], true),
            (&long, false),
            ("", false),
            ("a/b", false),
            ("a b", false),
            ("é", false),
        ] {
            let server = RelayServer::new(None, false, &MaskToken).unwrap();
            let made = RelayCredentials::new(server, id, Secret::new(String::new()));
            assert_eq!(made.is_ok(), is_good, "{id}");
        }
    }
}
