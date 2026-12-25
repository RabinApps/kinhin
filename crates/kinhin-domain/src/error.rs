//! What went wrong, in the terms the engine and the CLI act on.

use std::error::Error;
use std::fmt;

use crate::{ForgeId, RedactedText};

/// What kind of problem an error represents, independent of which subsystem raised it. The CLI turns it into the exit
/// code.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ErrorCategory {
    /// The config file is missing, unreadable or invalid.
    Config,
    /// A forge rejected the token, or none is stored.
    Auth,
    /// A runtime, image, daemon or engine failure.
    Runtime,
    /// Anything else.
    Other,
}

/// Why a forge does not let kinhin work with a token. A client can tell the user what to do about it without reading the
/// message.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AccessProblem {
    /// No answer arrived from the server.
    Unreachable,
    /// The server does not accept the token.
    TokenRefused,
    /// The token is good and may not do all that kinhin needs.
    MissingPermission,
    /// The server does not have the scope, or does not show it to the token.
    NotFound,
    /// Too many requests came.
    RateLimited,
    /// The server failed itself.
    ServerError,
}

/// An error that classifies itself into one of the [`ErrorCategory`] kinds.
pub trait CategorizedError: Error + Send + Sync {
    /// The kind of problem.
    fn category(&self) -> ErrorCategory;

    /// What kept kinhin from using the token, if it is about that.
    fn access_problem(&self) -> Option<AccessProblem> {
        None
    }
}

/// The error of one runtime or forge implementation, whose type this crate cannot name. Displays as that error does and
/// keeps it, so a caller that knows the provider can still look inside.
#[derive(Debug)]
pub struct ProviderError(Box<dyn CategorizedError>);

impl ProviderError {
    /// Wraps a provider's own error.
    #[must_use]
    pub fn new(error: impl CategorizedError + 'static) -> Self {
        Self(Box::new(error))
    }

    /// The provider's error, when it is an `E`.
    #[must_use]
    pub fn downcast_ref<E: Error + 'static>(&self) -> Option<&E> {
        let error: &(dyn Error + 'static) = &*self.0;
        error.downcast_ref()
    }
}

impl fmt::Display for ProviderError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        self.0.fmt(formatter)
    }
}

impl Error for ProviderError {
    fn source(&self) -> Option<&(dyn Error + 'static)> {
        self.0.source()
    }
}

impl CategorizedError for ProviderError {
    fn category(&self) -> ErrorCategory {
        self.0.category()
    }

    fn access_problem(&self) -> Option<AccessProblem> {
        self.0.access_problem()
    }
}

/// A [`Runtime`](crate::Runtime) call that failed.
#[derive(Debug, thiserror::Error)]
pub enum RuntimeError {
    /// The caller cancelled the work.
    #[error("the operation was cancelled")]
    Cancelled,
    /// The runtime has no live step output; the forge's log is used instead.
    #[error("this runtime cannot stream live step output")]
    StreamUnsupported,
    /// The runtime has no runners that go one by one.
    #[error("this runtime cannot remove one runner of an instance")]
    RemovalUnsupported,
    /// The runtime's own error.
    #[error(transparent)]
    Provider(ProviderError),
}

impl<E: CategorizedError + 'static> From<E> for RuntimeError {
    fn from(error: E) -> Self {
        Self::Provider(ProviderError::new(error))
    }
}

impl RuntimeError {
    /// The kind of problem.
    #[must_use]
    pub fn category(&self) -> ErrorCategory {
        match self {
            Self::Cancelled | Self::StreamUnsupported | Self::RemovalUnsupported => ErrorCategory::Other,
            Self::Provider(error) => error.category(),
        }
    }
}

/// A [`Forge`](crate::Forge) call that failed.
#[derive(Debug, thiserror::Error)]
pub enum ForgeError {
    /// The caller cancelled the work.
    #[error("the operation was cancelled")]
    Cancelled,
    /// A runner id that is not in the forge's format; the request was not sent.
    #[error("'{id}' is not a {} runner id", .forge.display_name())]
    InvalidRunnerId {
        /// The forge that numbers its runners.
        forge: ForgeId,
        /// The id it was given.
        id: String,
    },
    /// The forge gave no credential for an instance's runners.
    #[error("runner registration failed on {instance}: {reason}")]
    RegistrationFailed {
        /// The instance or account.
        instance: String,
        /// Why, at most 300 characters.
        reason: RedactedText,
    },
    /// The forge client's own error.
    #[error(transparent)]
    Provider(ProviderError),
}

impl<E: CategorizedError + 'static> From<E> for ForgeError {
    fn from(error: E) -> Self {
        Self::Provider(ProviderError::new(error))
    }
}

impl ForgeError {
    /// [`ForgeError::RegistrationFailed`] for an instance, or for the account when no instance is known yet.
    #[must_use]
    pub fn registration_failed(instance: &impl fmt::Display, reason: RedactedText) -> Self {
        Self::RegistrationFailed {
            instance: instance.to_string(),
            reason,
        }
    }

    /// The kind of problem.
    #[must_use]
    pub fn category(&self) -> ErrorCategory {
        match self {
            Self::Cancelled => ErrorCategory::Other,
            Self::InvalidRunnerId { .. } | Self::RegistrationFailed { .. } => ErrorCategory::Runtime,
            Self::Provider(error) => error.category(),
        }
    }

    /// What kept kinhin from using the token, if it is about that.
    #[must_use]
    pub fn access_problem(&self) -> Option<AccessProblem> {
        match self {
            Self::Cancelled | Self::InvalidRunnerId { .. } | Self::RegistrationFailed { .. } => None,
            Self::Provider(error) => error.access_problem(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::InstanceNaming;
    use crate::redacted::tests::MaskToken;

    #[derive(Debug, thiserror::Error)]
    #[error("tart list failed: no such file")]
    struct ToolError(#[source] std::io::Error);

    impl CategorizedError for ToolError {
        fn category(&self) -> ErrorCategory {
            ErrorCategory::Runtime
        }
    }

    fn tool_error() -> ToolError {
        ToolError(std::io::ErrorKind::NotFound.into())
    }

    #[test]
    fn a_provider_error_keeps_its_message_kind_type_and_source() {
        let error = RuntimeError::from(tool_error());
        assert_eq!(error.to_string(), "tart list failed: no such file");
        assert_eq!(error.category(), ErrorCategory::Runtime);
        assert_eq!(error.source().unwrap().to_string(), "entity not found");
        let provider = ProviderError::new(tool_error());
        assert_eq!(
            provider.downcast_ref::<ToolError>().unwrap().0.kind(),
            std::io::ErrorKind::NotFound
        );
        assert!(provider.downcast_ref::<std::io::Error>().is_none());

        let error = ForgeError::from(tool_error());
        assert_eq!(error.to_string(), "tart list failed: no such file");
        assert_eq!(
            (error.category(), error.access_problem()),
            (ErrorCategory::Runtime, None)
        );
    }

    // ErrorCategoryTests, for the errors this crate has.
    #[test]
    fn categories_match_swift() {
        assert_eq!(RuntimeError::Cancelled.category(), ErrorCategory::Other);
        assert_eq!(RuntimeError::StreamUnsupported.category(), ErrorCategory::Other);
        assert_eq!(
            RuntimeError::StreamUnsupported.to_string(),
            "this runtime cannot stream live step output"
        );
        assert_eq!(RuntimeError::RemovalUnsupported.category(), ErrorCategory::Other);
        assert_eq!(ForgeError::Cancelled.category(), ErrorCategory::Other);
        let error = ForgeError::InvalidRunnerId {
            forge: ForgeId::AzureDevOps,
            id: "x".to_owned(),
        };
        assert_eq!(
            (error.category(), error.access_problem()),
            (ErrorCategory::Runtime, None)
        );
        assert_eq!(error.to_string(), "'x' is not a Azure DevOps runner id");
    }

    #[test]
    fn a_registration_failure_names_the_instance_and_masks_the_reason() {
        let id = InstanceNaming::default().instance_id("kinhin-1").unwrap();
        let error = ForgeError::registration_failed(&id, RedactedText::new("exit 1: ghp_token", &MaskToken));
        assert_eq!(
            error.to_string(),
            "runner registration failed on kinhin-1: exit 1: [REDACTED]"
        );
        assert_eq!(error.category(), ErrorCategory::Runtime);
    }
}
