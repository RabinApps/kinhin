//! What can go wrong with recipes and the service that keeps them. The texts are Swift's.

use kinhin_domain::{CategorizedError, ErrorCategory};

use super::{ProServer, RecipeImageError, RecipeWorkspace, SecretFinding, ServiceCode, ServiceFailure};

/// Why a recipe cannot be saved, downloaded or used.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum RecipeError {
    /// A document is no recipe that this version accepts.
    #[error("this isn't a recipe kinhin can use: {0}")]
    InvalidDocument(String),
    /// A document is not the one that its hash names.
    #[error(
        "the recipe doesn't match its SHA-256, so it was changed or damaged on the way. Nothing was used; try again, \
         and tell the workspace's owner if it happens twice"
    )]
    HashMismatch,
    /// It has more bytes than the service takes.
    #[error("the recipe is over the {} KB limit; shorten the setup script", .0 / 1024)]
    TooLarge(usize),
    /// The name of a recipe, of a workspace or of an image here cannot be used, and why.
    #[error("{0}")]
    InvalidName(String),
    /// The address of a server cannot be used, and why.
    #[error("the server address can't be used: {0}")]
    InvalidServer(String),
    /// A token cannot be used, and why.
    #[error("the token can't be used: {0}")]
    InvalidToken(String),
    /// There is no token for this server.
    #[error(
        "no Kinhin Pro token is stored for {server}. Run: kinhin recipe login{}",
        option(server)
    )]
    NotSignedIn {
        /// Its origin.
        server: String,
    },
    /// Signing in with the browser did not work, and why.
    #[error("you are not signed in: {0}")]
    SignInFailed(String),
    /// The server sent the request on, which is never followed.
    #[error(
        "{0} redirected the request somewhere else. kinhin doesn't follow it, so your token stays with that server. \
         Check the address"
    )]
    Redirected(String),
    /// No answer arrived.
    #[error("couldn't reach {server}: {reason}")]
    Unreachable {
        /// Its origin.
        server: String,
        /// What went wrong.
        reason: String,
    },
    /// The answer is not what the contract says.
    #[error("the server's answer can't be used: {0}")]
    UnexpectedAnswer(String),
    /// The service refused.
    #[error("{0}")]
    Service(ServiceFailure),
    /// The token belongs to no workspace.
    #[error("this token belongs to no workspace, so there is nowhere to keep recipes")]
    NoWorkspace,
    /// The user has to say which workspace.
    #[error("you belong to more than one workspace. Pick one with --workspace ID:\n{}", lines(.0))]
    WorkspaceRequired(Vec<RecipeWorkspace>),
    /// The config cannot be turned into a recipe.
    #[error("{0}")]
    NotBuildable(String),
    /// There seem to be secrets in it.
    #[error("the recipe seems to hold secrets, so it was not saved:\n{}", lines(.0))]
    SecretsFound(Vec<SecretFinding>),
    /// It cannot be used here. Nothing was written.
    #[error("{0}")]
    NotUsable(String),
    /// Something here changed between the question and the answer. Nothing was written.
    #[error("{0} changed while you were reading the recipe, so nothing was written. Run the command again")]
    Changed(String),
    /// The finished image of a recipe cannot be moved.
    #[error(transparent)]
    Image(#[from] RecipeImageError),
}

fn option(server: &str) -> String {
    if server == ProServer::PUBLIC {
        String::new()
    } else {
        format!(" --server {server}")
    }
}

fn lines<T: ToString>(things: &[T]) -> String {
    let lines: Vec<_> = things.iter().map(|thing| format!("  {}", thing.to_string())).collect();
    lines.join("\n")
}

impl CategorizedError for RecipeError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::NotSignedIn { .. } | Self::SignInFailed(_) | Self::InvalidToken(_) => ErrorCategory::Auth,
            Self::Image(error) => error.category(),
            Self::Service(failure) if failure.code == ServiceCode::Unauthenticated => ErrorCategory::Auth,
            Self::Service(_)
            | Self::Redirected(_)
            | Self::Unreachable { .. }
            | Self::UnexpectedAnswer(_)
            | Self::HashMismatch => ErrorCategory::Runtime,
            Self::NotBuildable(_) | Self::Changed(_) => ErrorCategory::Config,
            _ => ErrorCategory::Other,
        }
    }
}
