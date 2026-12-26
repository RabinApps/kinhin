//! The containers and volumes of this machine: `containers_list`, the `container_*` methods and `volume_delete`.
//! `ContainersModel.swift`.
//!
//! They are the user's, and any of them can be changed, but not an instance of kinhin's own that is in use. Swift's app
//! removes that too. Here its owner has to do it, which also ends the job and takes the runner off the forge.

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_domain::{RuntimeId, VmRecord};
use kinhin_runtimes::{Container, ContainerTool, InstanceLedger, Lease};
use kinhin_schema::rpc::{self, ContainersListReply, ContainersListReplyContainer};
use tokio_util::sync::CancellationToken;

use super::{Fleet, Service};
use crate::call::{ContainerAction, ContainerCall};
use crate::fleet_status::resource_usage;
use crate::{Answer, Refusal, Workshop};

/// Which instances are kinhin's. A record is written before its instance is made, so look for the containers first: then
/// each of kinhin's that was found has one.
#[derive(Default)]
struct Records {
    fleet: Vec<VmRecord>,
    /// Those that the fleet does not know, such as the container of a task.
    leases: Vec<Lease>,
    /// The leases whose owner is alive.
    live: Vec<Lease>,
}

impl Records {
    fn read(workshop: &Workshop, of_engine: Vec<VmRecord>) -> Result<Self, Refusal> {
        let mut fleet = workshop.instance_records().map_err(Refusal::new)?;
        fleet.extend(of_engine);
        let (folder, os) = (workshop.paths.state().join("instances"), Arc::clone(&workshop.os));
        let ledger = InstanceLedger::new(folder, os, workshop.log.clone());
        let live = ledger.live()?;
        let leases = ledger.recorded()?;
        Ok(Self { fleet, leases, live })
    }

    fn of_fleet(&self, runtime: RuntimeId, name: &str) -> Option<&VmRecord> {
        let mut records = self.fleet.iter();
        records.find(|record| record.id == name && record.runtime_id() == Some(runtime))
    }

    fn manages(&self, runtime: RuntimeId, name: &str) -> bool {
        self.of_fleet(runtime, name).is_some() || has(&self.leases, runtime, name)
    }

    /// Why nobody but kinhin may change this container now.
    fn objection(&self, runtime: RuntimeId, name: &str) -> Option<String> {
        if self.of_fleet(runtime, name).is_some() {
            return Some(format!(
                "{name} is an instance of the fleet, so its container is not changed behind the fleet's back. Delete the \
                 instance (delete_vm) instead: that also ends its job and removes its runner"
            ));
        }
        has(&self.live, runtime, name).then(|| {
            format!("{name} runs a task or a check of kinhin, which removes it at the end. Cancel that (task_cancel) instead")
        })
    }
}

fn has(leases: &[Lease], runtime: RuntimeId, name: &str) -> bool {
    leases
        .iter()
        .any(|lease| lease.runtime == runtime && lease.name == name)
}

impl Service {
    pub(super) async fn containers(&self, asked: ContainerCall) -> Result<Answer, Refusal> {
        match asked {
            ContainerCall::List { runtime } => self.list_containers(runtime).await,
            ContainerCall::Change { action, runtime, id } => {
                let tool = self.container_tool(runtime).await?;
                let done = self.change_container(&tool, action, &id).await;
                done.map_err(|why| self.masked(&why))
            }
            ContainerCall::DeleteVolume { runtime, name } => {
                let tool = self.container_tool(runtime).await?;
                let done = tool.delete_volume(&name, &CancellationToken::new()).await;
                done.map_err(|error| self.masked(&error.into()))?;
                self.log().info("containers", &format!("deleted the volume {name}"));
                Ok(Answer::empty())
            }
        }
    }

    /// What a tool said can hold anything.
    fn masked(&self, why: &Refusal) -> Refusal {
        Refusal::new(self.workshop.without_secrets(why.reason(), None))
    }

    /// The tools that are installed, the one of the first choice first.
    async fn container_tools(&self) -> Result<Vec<ContainerTool>, Refusal> {
        self.workshop.away(|workshop| workshop.outside.container_tools()).await
    }

    async fn container_tool(&self, runtime: RuntimeId) -> Result<ContainerTool, Refusal> {
        let mut tools = self.container_tools().await?.into_iter();
        let found = tools.find(|tool| tool.runtime() == runtime);
        found.ok_or_else(|| Refusal::new(format!("{} is not installed", title(runtime))))
    }

    async fn records(&self) -> Result<Records, Refusal> {
        let of_engine = match self.fleet() {
            Fleet::Present(built) => built.engine.status().records,
            Fleet::Missing(_) => Vec::new(),
        };
        let read = move |workshop: &Workshop| Records::read(workshop, of_engine);
        self.workshop.away(read).await.flatten()
    }

    async fn list_containers(&self, runtime: Option<RuntimeId>) -> Result<Answer, Refusal> {
        let tools = self.container_tools().await?;
        let installed = tools.iter().map(|tool| on_the_wire(tool.runtime())).collect();
        let first = tools.first().map_or(RuntimeId::Docker, ContainerTool::runtime);
        let runtime = runtime.unwrap_or(first);
        let mut reply = ContainersListReply {
            containers: Vec::new(),
            installed,
            runtime: on_the_wire(runtime),
            volumes: Vec::new(),
        };
        if let Some(tool) = tools.iter().find(|tool| tool.runtime() == runtime) {
            let found = self.fill(&mut reply, tool).await;
            found.map_err(|why| self.masked(&why))?;
        }
        Answer::with(&reply)
    }

    async fn fill(&self, reply: &mut ContainersListReply, tool: &ContainerTool) -> Result<(), Refusal> {
        let cancel = CancellationToken::new();
        let (containers, volumes) = tokio::join!(tool.containers(&cancel), tool.volumes(&cancel));
        let containers = containers?;
        reply.volumes = volumes?;
        // A list without the marks is better than none. What changes a container does not go on without them.
        let records = self.records().await.unwrap_or_else(|why| {
            let text = format!("cannot tell which containers are kinhin's: {}", why.reason());
            self.log().warn("containers", &text);
            Records::default()
        });
        let mut usage = if containers.iter().any(Container::is_active) {
            let measured = tool.usage(&self.meter, &cancel).await;
            let warn = |error: &_| self.log().warn("containers", &format!("no usage: {error}"));
            measured.inspect_err(warn).unwrap_or_default()
        } else {
            BTreeMap::new()
        };
        let row = |container: Container| ContainersListReplyContainer {
            managed: records.manages(tool.runtime(), &container.name),
            pool: records
                .of_fleet(tool.runtime(), &container.name)
                .and_then(|record| record.pool.clone()),
            usage: usage
                .remove(&container.name)
                .filter(|_| container.is_active())
                .map(resource_usage),
            id: container.id,
            image: container.image,
            name: container.name,
            state: container.state,
            status: container.status,
        };
        reply.containers = containers.into_iter().map(row).collect();
        Ok(())
    }

    async fn change_container(
        &self,
        tool: &ContainerTool,
        action: ContainerAction,
        id: &str,
    ) -> Result<Answer, Refusal> {
        let cancel = CancellationToken::new();
        let container = tool.find(id, &cancel).await?;
        let records = self.records().await?;
        if let Some(objection) = records.objection(tool.runtime(), &container.name) {
            return Err(Refusal::new(objection));
        }
        let done = match action {
            ContainerAction::Start => tool.start(&container, &cancel).await.map(|()| "started"),
            ContainerAction::Stop => tool.stop(&container, &cancel).await.map(|()| "stopped"),
            ContainerAction::Restart => tool.restart(&container, &cancel).await.map(|()| "restarted"),
            ContainerAction::Delete => tool.delete(&container, &cancel).await.map(|()| "deleted"),
        };
        let text = format!("{} the container {} ({id})", done?, container.name);
        self.log().info("containers", &text);
        Ok(Answer::empty())
    }
}

/// What the user calls it.
const fn title(runtime: RuntimeId) -> &'static str {
    match runtime {
        RuntimeId::AppleContainer => "Apple container",
        RuntimeId::Docker | RuntimeId::Tart | RuntimeId::HyperV | RuntimeId::Host => "Docker",
    }
}

/// The others have no containers here.
const fn on_the_wire(runtime: RuntimeId) -> rpc::RuntimeId {
    match runtime {
        RuntimeId::AppleContainer => rpc::RuntimeId::AppleContainer,
        RuntimeId::Docker | RuntimeId::Tart | RuntimeId::HyperV | RuntimeId::Host => rpc::RuntimeId::Docker,
    }
}
