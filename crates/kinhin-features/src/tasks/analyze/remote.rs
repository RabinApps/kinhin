//! Where a checkout comes from. Git is not asked: whoever wrote the checkout can have it run programs. What this does not
//! understand counts as no remote.

/// The URL of `origin` in the text of a `.git/config`, without a login.
pub(super) fn origin(config: &str) -> Option<String> {
    let (mut is_origin, mut url) = (false, None);
    for line in config.lines() {
        let mut line = line.trim();
        if let Some(header) = line.strip_prefix('[') {
            let rest = header.split_once('"').and_then(|(name, rest)| {
                let is_remote = name.trim().eq_ignore_ascii_case("remote");
                rest.strip_prefix("origin\"]").filter(|_| is_remote)
            });
            is_origin = rest.is_some();
            // A key can stand behind the header.
            line = rest.unwrap_or_default().trim();
        }
        let entry = line.split_once('=').filter(|_| is_origin);
        if let Some((_, value)) = entry.filter(|(key, _)| key.trim().eq_ignore_ascii_case("url")) {
            // The last one counts, as for git.
            url = Some(unquoted(value));
        }
    }
    url.and_then(|url| without_login(&url))
}

/// A value without its quotes and the comment behind it. An escape stays, and is then refused.
fn unquoted(value: &str) -> String {
    let mut is_quoted = false;
    let mut text = String::new();
    for character in value.trim().chars() {
        if character == '"' {
            is_quoted = !is_quoted;
        } else if !is_quoted && matches!(character, '#' | ';') {
            break;
        } else {
            text.push(character);
        }
    }
    text.trim_end().to_owned()
}

/// `url` as anyone may read it, if it is one that git fetches from another machine.
fn without_login(url: &str) -> Option<String> {
    if url.contains(|c: char| c.is_control() || c.is_whitespace() || c == '\\') {
        return None;
    }
    let Some((scheme, rest)) = url.split_once("://") else {
        return without_login_scp(url);
    };
    let scheme = scheme.to_ascii_lowercase();
    if !["https", "http", "ssh", "git"].contains(&scheme.as_str()) {
        return None;
    }
    // A token can be there as well.
    let rest = rest.split(['?', '#']).next().unwrap_or_default();
    let (authority, path) = rest.split_once('/')?;
    let (user, host) = authority.rsplit_once('@').unwrap_or(("", authority));
    let user = if scheme == "ssh" { shown_user(user) } else { "" };
    (is_host(host) && is_path(path)).then(|| format!("{scheme}://{user}{host}/{path}"))
}

/// The short form of ssh: `git@github.com:acme/web.git`.
fn without_login_scp(url: &str) -> Option<String> {
    let (authority, path) = url.split_once(':')?;
    let (user, host) = authority.rsplit_once('@').unwrap_or(("", authority));
    // `C:` is a disk of Windows, and `ext::` has git run a program.
    let is_remote = host.len() > 1 && is_host(host) && is_path(path) && !path.starts_with(':');
    is_remote.then(|| format!("{}{host}:{path}", shown_user(user)))
}

/// The forges have all users log in as `git`. Any other name is that of someone.
fn shown_user(user: &str) -> &'static str {
    if user.split(':').next() == Some("git") {
        "git@"
    } else {
        ""
    }
}

/// Whether it is a host, with or without a port. One that starts with `-` would be an option of ssh.
fn is_host(host: &str) -> bool {
    let is_port = |port: &str| port.chars().all(|c| c.is_ascii_digit());
    let (name, port) = match host.rsplit_once(':') {
        Some((name, port)) if !host.ends_with(']') => (name, port),
        _ => (host, ""),
    };
    let inner = name.strip_prefix('[').and_then(|name| name.strip_suffix(']'));
    let is_name = inner.map_or_else(
        || {
            name.chars()
                .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_'))
        },
        |inner| inner.chars().all(|c| c.is_ascii_hexdigit() || matches!(c, ':' | '.')),
    );
    !name.is_empty() && !name.starts_with('-') && is_name && is_port(port)
}

/// An `@` in it means that the login was cut in the wrong place.
fn is_path(path: &str) -> bool {
    !path.is_empty() && !path.contains('@')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn origin_is_read_as_git_reads_it() {
        let config = "[core]\n\turl = https://no.example/a\n[Remote \"origin\"]\n\tfetch = +refs/heads/*\n\
                      \tURL = \"https://old.example/a\"\n\turl = https://new.example/a.git ; ours\n\
                      [remote \"other\"]\n\turl = https://other.example/a\n";
        assert_eq!(origin(config).as_deref(), Some("https://new.example/a.git"));
        let on_one_line = "[remote \"origin\"] url = git@host.example:a/b";
        assert_eq!(origin(on_one_line).as_deref(), Some("git@host.example:a/b"));
        for config in [
            "",
            "[remote \"origin\"]",
            "[branch \"origin\"]\nurl = https://a.example/b",
            "[core] url = x",
        ] {
            assert_eq!(origin(config), None, "{config}");
        }
    }

    #[test]
    fn a_login_is_taken_out() {
        let cases = [
            (
                "https://user:token@github.com/acme/web.git",
                "https://github.com/acme/web.git",
            ),
            (
                "https://token@git.example:8443/a?token=1#x",
                "https://git.example:8443/a",
            ),
            ("HTTP://a@b@host.example/x", "http://host.example/x"),
            ("git://host.example/x", "git://host.example/x"),
            ("ssh://git@host.example:22/x", "ssh://git@host.example:22/x"),
            ("ssh://git:secret@[::1]:22/x", "ssh://git@[::1]:22/x"),
            ("ssh://alice@[::1]/x", "ssh://[::1]/x"),
            ("git@github.com:acme/web.git", "git@github.com:acme/web.git"),
            ("alice:secret@host.example:x", ""),
            ("alice@host.example:x", "host.example:x"),
            ("host.example:x", "host.example:x"),
        ];
        for (url, cleaned) in cases {
            assert_eq!(without_login(url).unwrap_or_default(), cleaned, "{url}");
        }
    }

    #[test]
    fn what_is_no_other_machine_is_no_remote() {
        let urls = [
            "",
            "/srv/git/a",
            "../a",
            "file:///srv/a",
            "C:/work/a",
            "ext::sh -c touch",
            "host::touch",
            "host:",
            "-oProxyCommand=x:a",
            "ssh://-oProxyCommand=x/a",
            "https://host.example",
            "https://host.example/",
            "https:///a",
            "https://user:pa/ss@host.example/a",
            "https://user:1/ss@host.example/a",
            "https://host.example:port/a",
            "https://[x]/a",
            "https://host.example/a b",
            "https://host.example/a\\n",
        ];
        for url in urls {
            assert_eq!(without_login(url), None, "{url}");
        }
    }
}
