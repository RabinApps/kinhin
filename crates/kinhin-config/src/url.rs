//! The parts of a URL the config has rules about.

/// A URL taken apart. Reads what Foundation's `URL(string:)` reads: a character that has to be escaped is no error.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Url<'a> {
    scheme: &'a str,
    /// Whether it has a user name or a password.
    pub(crate) has_user: bool,
    /// The host, without the brackets of an IPv6 address.
    pub(crate) host: &'a str,
    pub(crate) path: &'a str,
    /// Whether it has a query or a fragment.
    has_suffix: bool,
}

impl<'a> Url<'a> {
    /// `text` as a URL with a host, or `None` when it is no such URL.
    pub(crate) fn parse(text: &'a str) -> Option<Self> {
        let (scheme, rest) = text.split_once("://")?;
        let is_allowed = |c: char| c.is_ascii_alphanumeric() || "+-.".contains(c);
        if !crate::text::is_word(scheme, |c| c.is_ascii_alphabetic(), is_allowed) {
            return None;
        }
        let end = rest.find(['?', '#']).unwrap_or(rest.len());
        let (base, suffix) = rest.split_at(end);
        let (authority, path) = base.split_at(base.find('/').unwrap_or(base.len()));
        let (user, address) = match authority.rsplit_once('@') {
            Some((user, address)) => (Some(user), address),
            None => (None, authority),
        };
        let (host, port) = match address.strip_prefix('[') {
            Some(address) => address.split_once(']')?,
            None => address.split_at(address.find(':').unwrap_or(address.len())),
        };
        let has_port = port.is_empty() || port.strip_prefix(':').is_some_and(is_port);
        (has_port && !host.is_empty()).then_some(Self {
            scheme,
            has_user: user.is_some(),
            host,
            path,
            has_suffix: !suffix.is_empty(),
        })
    }

    pub(crate) fn is_https(&self) -> bool {
        self.scheme.eq_ignore_ascii_case("https")
    }

    pub(crate) fn is_http(&self) -> bool {
        self.scheme.eq_ignore_ascii_case("http")
    }

    /// Whether this names the machine it is used on: `localhost`, `127.0.0.1` or `::1`.
    pub(crate) fn is_loopback(&self) -> bool {
        ["localhost", "127.0.0.1", "::1"].contains(&self.host.to_lowercase().as_str())
    }

    /// Whether this is only a scheme, a host and a path: an address other paths are added to.
    pub(crate) const fn is_plain(&self) -> bool {
        !self.has_user && !self.has_suffix
    }
}

fn is_port(text: &str) -> bool {
    text.bytes().all(|byte| byte.is_ascii_digit())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_url_is_taken_apart() {
        let plain = Url {
            scheme: "https",
            has_user: false,
            host: "h",
            path: "",
            has_suffix: false,
        };
        let user = Url {
            has_user: true,
            ..plain
        };
        let suffix = Url {
            has_suffix: true,
            ..plain
        };
        for (text, expected) in [
            ("https://h", Some(plain)),
            ("https://h:8080/a/b", Some(Url { path: "/a/b", ..plain })),
            ("https://h:", Some(plain)),
            ("https://[::1]:80", Some(Url { host: "::1", ..plain })),
            ("https://u:p@h", Some(user)),
            ("https://a@b@h", Some(user)),
            ("https://h?q=/x@y", Some(suffix)),
            ("https://h#f", Some(suffix)),
            (
                "git+ssh://h",
                Some(Url {
                    scheme: "git+ssh",
                    ..plain
                }),
            ),
            ("h", None),
            ("https:h", None),
            ("https:///path", None),
            ("1s://h", None),
            ("https://h:port", None),
            ("https://[::1", None),
            ("https://[::1]80", None),
        ] {
            assert_eq!(Url::parse(text), expected, "{text}");
        }
    }

    #[test]
    fn schemes_and_hosts_have_no_case() {
        assert!(Url::parse("HTTPS://h").unwrap().is_https());
        assert!(Url::parse("Http://h").unwrap().is_http());
        assert!(Url::parse("http://LocalHost").unwrap().is_loopback());
        assert!(!Url::parse("http://localhost.example.com").unwrap().is_loopback());
    }
}
