//! Which Kinhin Pro service, and which Relay.

use reqwest::Url;

use super::RecipeError;
use crate::address::is_this_machine;

/// A server: a scheme, a host and a port, and nothing else. Two spellings of one server have the same
/// [`origin`](Self::origin), which is what a stored token belongs to.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ProServer {
    url: Url,
    origin: String,
}

impl ProServer {
    /// The public service.
    pub const PUBLIC: &str = "https://pro.kinhin.dev";
    /// The Relay that signs people in to the public service.
    pub const PUBLIC_RELAY: &str = "https://relay.kinhin.dev";

    /// The server at `address`.
    ///
    /// # Errors
    /// When it is not only `https://host`. Plain http is for a server on this machine.
    pub fn new(address: &str) -> Result<Self, RecipeError> {
        let refused = |why: &str| RecipeError::InvalidServer(why.to_owned());
        // The address is not repeated in a message: it may hold a password.
        let url = Url::parse(address.trim()).ok();
        let url = url.filter(|url| url.has_host() && matches!(url.scheme(), "http" | "https"));
        let url = url.ok_or_else(|| refused("write it as https://host"))?;
        if !url.username().is_empty() || url.password().is_some() {
            return Err(refused("it must not hold a user name or password"));
        }
        if url.path() != "/" || url.query().is_some() || url.fragment().is_some() {
            return Err(refused("give only https://host, without a path"));
        }
        if url.scheme() == "http" && !is_this_machine(&url) {
            return Err(refused("plain http would send your token unprotected, so use https"));
        }
        let origin = url.origin().ascii_serialization();
        Ok(Self { url, origin })
    }

    /// `https://pro.kinhin.dev`: in lowercase, without a path and without the usual port of the scheme.
    #[must_use]
    pub fn origin(&self) -> &str {
        &self.origin
    }

    /// Whether it is the public service.
    #[must_use]
    pub fn is_public(&self) -> bool {
        self.origin == Self::PUBLIC
    }

    /// Whether it is on this machine, the one place where plain http is accepted.
    #[must_use]
    pub fn is_here(&self) -> bool {
        is_this_machine(&self.url)
    }

    /// Whether a token that names no server may go here: to the public service, or to this machine.
    #[must_use]
    pub fn takes_unbound_token(&self) -> bool {
        self.is_public() || self.is_here()
    }

    /// The address of `path` on it. Every part is checked by the caller to be a plain word.
    pub(super) fn at(&self, path: &str) -> String {
        format!("{}/{path}", self.origin)
    }

    /// Whether `url` leads to it.
    pub(super) fn has(&self, url: &Url) -> bool {
        self.url.origin() == url.origin()
    }
}
