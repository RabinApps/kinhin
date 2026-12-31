//! What a client asks about the image library.

use kinhin_domain::RuntimeId;
use kinhin_features::recipes::{RecipeGuest, RecipeSource};
use kinhin_schema::rpc::{
    LibraryDeleteRequest, LibraryGuest, LibraryImageRequest, LibraryImageSource, LibraryRequest,
    LibrarySavePlanRequest, LibrarySaveRequest, LibraryUsePlanRequest, LibraryUseRequest, RpcMethod,
};

use super::{Payload, Undecodable};
use crate::MachineJob;
use crate::library::{SaveAsked, UseAsked};

const NEEDS_RECIPE: Undecodable =
    Undecodable::Payload(r#"expected {"name": "...", "workspace": "...", "version"?: 1}"#);
const NEEDS_VERSION: Undecodable =
    Undecodable::Payload(r#"expected {"name": "...", "workspace": "...", "imageOfVersion"?: 1}"#);
const NEEDS_SOURCE: Undecodable = Undecodable::Payload(
    r#"expected {"source": {"runtime": "tart|appleContainer|docker", "name"?: "..."}, "guest"?: "macos|linux"}"#,
);
const NEEDS_USE: Undecodable = Undecodable::Payload(
    r#"expected {"name": "...", "workspace": "...", "version"?: 1, "localName"?: "...", "download": false}"#,
);

/// Something about the image library of Kinhin Pro.
#[derive(Clone, Debug, PartialEq)]
pub enum LibraryCall {
    /// Answers a `LibraryReply`.
    Overview {
        /// The workspace to show, or the first one.
        workspace: Option<String>,
    },
    /// Asks for a code to approve in a browser. Answers a `LibrarySignInReply`.
    SignIn,
    /// Answers a `LibrarySignInStatusReply`.
    SignInStatus,
    /// Waits for the approval no more.
    CancelSignIn,
    /// Answers a `LibrarySignOutReply`.
    SignOut,
    /// Answers a `LibraryImageReply`.
    Image(LibraryImageRequest),
    /// Deletes a recipe, or a finished image of it, for everybody in the workspace.
    Delete(LibraryDeleteRequest),
    /// What saving an image would send. Answers a `LibrarySavePlanReply`.
    PlanSave {
        /// The image.
        source: RecipeSource,
        /// What it runs, for a base whose name does not tell.
        guest: Option<RecipeGuest>,
    },
    /// What using a recipe would change on this machine. Answers a `LibraryUsePlanReply`.
    PlanUse(UseAsked),
}

impl Payload<'_> {
    /// What the `library_*` methods ask. It comes last, so another method is one that nobody knows.
    pub(super) fn about_library(&self) -> Result<LibraryCall, Undecodable> {
        match &self.request.method {
            RpcMethod::LibrarySignIn => Ok(LibraryCall::SignIn),
            RpcMethod::LibrarySignInStatus => Ok(LibraryCall::SignInStatus),
            RpcMethod::LibrarySignInCancel => Ok(LibraryCall::CancelSignIn),
            RpcMethod::LibrarySignOut => Ok(LibraryCall::SignOut),
            RpcMethod::LibraryImage => self.read().map(LibraryCall::Image).ok_or(NEEDS_RECIPE),
            RpcMethod::LibraryDelete => self.read().map(LibraryCall::Delete).ok_or(NEEDS_VERSION),
            RpcMethod::LibrarySavePlan => self.read().and_then(save_plan).ok_or(NEEDS_SOURCE),
            RpcMethod::LibraryUsePlan => self.read().and_then(use_plan).ok_or(NEEDS_USE),
            RpcMethod::Library => Ok(LibraryCall::Overview {
                workspace: self.read().and_then(|asked: LibraryRequest| asked.workspace),
            }),
            _ => Err(Undecodable::Method),
        }
    }
}

fn save_plan(asked: LibrarySavePlanRequest) -> Option<LibraryCall> {
    Some(LibraryCall::PlanSave {
        source: source(asked.source)?,
        guest: guest(asked.guest.as_ref()).ok()?,
    })
}

fn use_plan(asked: LibraryUsePlanRequest) -> Option<LibraryCall> {
    let version = asked.version.map(u64::try_from).transpose().ok()?;
    Some(LibraryCall::PlanUse(UseAsked {
        name: asked.name,
        workspace: asked.workspace,
        version,
        local_name: asked.local_name,
        download: asked.download,
    }))
}

pub(super) fn save(asked: LibrarySaveRequest) -> Option<MachineJob> {
    Some(MachineJob::SaveLibraryImage(Box::new(SaveAsked {
        source: source(asked.source)?,
        guest: guest(asked.guest.as_ref()).ok()?,
        name: asked.name,
        workspace: asked.workspace,
        with_image: asked.with_image,
        allow_secrets: asked.allow_secrets,
        force: asked.force,
    })))
}

pub(super) fn use_image(asked: LibraryUseRequest) -> Option<MachineJob> {
    let version = u64::try_from(asked.version).ok()?;
    Some(MachineJob::UseLibraryImage {
        asked: Box::new(UseAsked {
            name: asked.name,
            workspace: asked.workspace,
            version: Some(version),
            local_name: asked.local_name,
            download: asked.download,
        }),
        build: asked.build,
        confirmation: asked.confirmation,
    })
}

fn source(asked: LibraryImageSource) -> Option<RecipeSource> {
    match RuntimeId::from_raw(asked.runtime.as_str())? {
        RuntimeId::Tart => Some(asked.name.map_or(RecipeSource::MainTart, RecipeSource::Tart)),
        RuntimeId::AppleContainer => Some(RecipeSource::Container { pool: asked.name }),
        RuntimeId::Docker => Some(RecipeSource::Docker),
        _ => None,
    }
}

/// What a base runs, when that is said. A system that this version does not know is an error.
fn guest(asked: Option<&LibraryGuest>) -> Result<Option<RecipeGuest>, Undecodable> {
    match asked {
        None => Ok(None),
        Some(LibraryGuest::Macos) => Ok(Some(RecipeGuest::MacOs)),
        Some(LibraryGuest::Linux) => Ok(Some(RecipeGuest::Linux)),
        Some(LibraryGuest::Unknown(_)) => Err(NEEDS_SOURCE),
    }
}
