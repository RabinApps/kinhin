//! What a client asks about the containers and volumes of this machine.

use kinhin_domain::RuntimeId;
use kinhin_schema::rpc::{self, ContainerRequest, ContainersListRequest, RpcMethod, VolumeDeleteRequest};

use super::{Payload, Undecodable};

const NEEDS_RUNTIME: Undecodable = Undecodable::Payload(r#"expected {"runtime"?: "docker" or "appleContainer"}"#);
const NEEDS_CONTAINER: Undecodable =
    Undecodable::Payload(r#"expected {"runtime": "docker" or "appleContainer", "id": "..."}"#);
const NEEDS_VOLUME: Undecodable =
    Undecodable::Payload(r#"expected {"runtime": "docker" or "appleContainer", "name": "..."}"#);

/// Something about the containers and volumes of Docker or Apple's `container`, also those that are not kinhin's. A
/// `runtime` is one of these two.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ContainerCall {
    /// Answers a `ContainersListReply`.
    List {
        /// The runtime, or the first that is installed.
        runtime: Option<RuntimeId>,
    },
    /// Changes one container. Returns when that is done.
    Change {
        /// What to do with it.
        action: ContainerAction,
        /// Whose container it is.
        runtime: RuntimeId,
        /// Its full id.
        id: String,
    },
    /// Deletes a volume with all that is in it.
    DeleteVolume {
        /// Whose volume it is.
        runtime: RuntimeId,
        /// Its name.
        name: String,
    },
}

/// What to do with a container.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ContainerAction {
    /// Starts it.
    Start,
    /// Stops it.
    Stop,
    /// Stops it if it runs, and starts it.
    Restart,
    /// Stops it if it runs, and removes it. Its volumes stay.
    Delete,
}

impl Payload<'_> {
    /// What `containers_list`, the `container_*` methods and `volume_delete` ask.
    pub(super) fn about_containers(&self) -> Result<ContainerCall, Undecodable> {
        match &self.request.method {
            RpcMethod::ContainerStart => self.container(ContainerAction::Start),
            RpcMethod::ContainerStop => self.container(ContainerAction::Stop),
            RpcMethod::ContainerRestart => self.container(ContainerAction::Restart),
            RpcMethod::ContainerDelete => self.container(ContainerAction::Delete),
            RpcMethod::VolumeDelete => self.volume().ok_or(NEEDS_VOLUME),
            _ if self.request.payload.is_none() => Ok(ContainerCall::List { runtime: None }),
            // Wrong parameters are no reason to show the containers of another runtime than the client meant.
            _ => self.list().ok_or(NEEDS_RUNTIME),
        }
    }

    fn list(&self) -> Option<ContainerCall> {
        let asked: ContainersListRequest = self.read()?;
        let runtime = asked.runtime.as_ref().map(with_containers);
        // `None` for one without containers, and `Some(None)` when none was named.
        let runtime = runtime.map_or(Some(None), |runtime| runtime.map(Some))?;
        Some(ContainerCall::List { runtime })
    }

    fn container(&self, action: ContainerAction) -> Result<ContainerCall, Undecodable> {
        let change = |asked: ContainerRequest| {
            Some(ContainerCall::Change {
                action,
                runtime: with_containers(&asked.runtime)?,
                id: asked.id,
            })
        };
        self.read().and_then(change).ok_or(NEEDS_CONTAINER)
    }

    fn volume(&self) -> Option<ContainerCall> {
        let asked: VolumeDeleteRequest = self.read()?;
        Some(ContainerCall::DeleteVolume {
            runtime: with_containers(&asked.runtime)?,
            name: asked.name,
        })
    }
}

/// `runtime`, if its instances are containers.
fn with_containers(runtime: &rpc::RuntimeId) -> Option<RuntimeId> {
    match runtime {
        rpc::RuntimeId::Docker => Some(RuntimeId::Docker),
        rpc::RuntimeId::AppleContainer => Some(RuntimeId::AppleContainer),
        rpc::RuntimeId::Tart | rpc::RuntimeId::Host | rpc::RuntimeId::Unknown(_) => None,
    }
}
