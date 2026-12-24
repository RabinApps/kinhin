//! The Bitbucket credential of one runner. It stays outside every guest, so it is in no argument, no environment and no
//! log.

use kinhin_domain::Secret;

use crate::Error;

/// `workspace|repository|runner|client id|secret`, the repository empty for a runner of the whole workspace.
#[derive(Clone, Debug)]
pub struct Credential {
    /// The workspace, as `{uuid}`.
    pub workspace: String,
    /// The repository, as `{uuid}`; empty for the whole workspace.
    pub repository: String,
    /// The runner, as `{uuid}`.
    pub runner: String,
    /// The OAuth client.
    pub client_id: String,
    /// What proves to Bitbucket that this is the runner. Good for more than one job.
    pub secret: Secret<String>,
}

impl Credential {
    /// Reads the five parts.
    ///
    /// # Errors
    /// [`Error::Refused`] when they are not what Bitbucket gives. The message has nothing of them.
    pub fn parse(bundle: &str) -> Result<Self, Error> {
        let parts: Vec<_> = bundle.split('|').collect();
        let read = || {
            let [workspace, repository, runner, client_id, secret] = parts.as_slice() else {
                return None;
            };
            let is_plain = |text: &str| !text.is_empty() && text.bytes().all(|byte| byte.is_ascii_graphic());
            let is_whole = is_plain(client_id) && is_plain(secret);
            let repository = if repository.is_empty() {
                Some(String::new())
            } else {
                uuid(repository)
            };
            uuid(workspace)
                .zip(uuid(runner))
                .zip(repository)
                .filter(|_| is_whole)
                .map(|((workspace, runner), repository)| Self {
                    workspace,
                    repository,
                    runner,
                    client_id: (*client_id).to_owned(),
                    secret: Secret::new((*secret).to_owned()),
                })
        };
        read().ok_or_else(|| Error::refused("a malformed Bitbucket runner credential"))
    }

    /// The folder below the work directory that the runner keeps its files in: its id without the braces.
    #[must_use]
    pub fn folder(&self) -> &str {
        self.runner.trim_matches(['{', '}'])
    }

    /// The one argument of Java that every user of this machine could otherwise read, in the quoting of a Java argument
    /// file. It goes through a FIFO.
    #[must_use]
    pub fn secret_argument(&self) -> Secret<String> {
        let value = self.secret.expose().replace('\\', r"\\").replace('"', "\\\"");
        Secret::new(format!(
            "\"-Dbitbucket.pipelines.runner.oauth.client.secret={value}\"\n"
        ))
    }
}

/// `{uuid}`, as the runner wants it. It becomes the name of a folder, so nothing else may be in it.
fn uuid(text: &str) -> Option<String> {
    let braced = text.strip_prefix('{').and_then(|text| text.strip_suffix('}'));
    let bare = braced.unwrap_or(text);
    let is_right = |(index, byte): (usize, u8)| match index {
        8 | 13 | 18 | 23 => byte == b'-',
        _ => byte.is_ascii_hexdigit(),
    };
    (bare.len() == 36 && bare.bytes().enumerate().all(is_right)).then(|| format!("{{{bare}}}"))
}
