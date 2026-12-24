//! Why a script could not be built.

use kinhin_domain::{CategorizedError, ErrorCategory, ForgeId, RegistrationGuest};

/// A script that was not built.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum BootstrapError {
    /// The Rust engine has no script for this forge in this kind of guest yet; the Swift engine does.
    #[error("registering a {} runner {} is not ported to the Rust engine yet", .forge.display_name(), guest_name(*.guest))]
    NotPorted {
        /// The forge asked for.
        forge: ForgeId,
        /// The kind of guest asked for.
        guest: RegistrationGuest,
    },
    /// A runner release that is not a plain dotted version. It would become part of a script and a download URL.
    #[error("'{0}' is not a runner version, such as 3.5.0")]
    InvalidVersion(String),
}

impl CategorizedError for BootstrapError {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}

const fn guest_name(guest: RegistrationGuest) -> &'static str {
    match guest {
        RegistrationGuest::TartVm => "in a Tart VM",
        RegistrationGuest::LinuxContainer => "in a Linux container",
        RegistrationGuest::Host => "on the host itself",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_error_names_what_is_missing() {
        let not_ported = |forge, guest| BootstrapError::NotPorted { forge, guest };
        for (error, message) in [
            (
                not_ported(ForgeId::Gitea, RegistrationGuest::TartVm),
                "registering a Gitea runner in a Tart VM is not ported to the Rust engine yet",
            ),
            (
                not_ported(ForgeId::GitHub, RegistrationGuest::LinuxContainer),
                "registering a GitHub runner in a Linux container is not ported to the Rust engine yet",
            ),
            (
                not_ported(ForgeId::Forgejo, RegistrationGuest::Host),
                "registering a Forgejo runner on the host itself is not ported to the Rust engine yet",
            ),
            (
                BootstrapError::InvalidVersion("3".to_owned()),
                "'3' is not a runner version, such as 3.5.0",
            ),
        ] {
            assert_eq!(error.to_string(), message);
            assert_eq!(error.category(), ErrorCategory::Runtime, "{message}");
        }
    }
}
