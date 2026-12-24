//! Where requests go.

use reqwest::Url;

/// Whether `url` leads to this machine, so that nobody else sees what is sent there.
pub(crate) fn is_this_machine(url: &Url) -> bool {
    matches!(url.host_str(), Some("localhost" | "127.0.0.1" | "[::1]"))
}
