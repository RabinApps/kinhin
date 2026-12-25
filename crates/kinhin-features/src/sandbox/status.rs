//! Whether the sandbox can be used on this machine, and what it allows. The data of the page Isolation.

use std::io;

use kinhin_config::{HostProbe, SandboxProfile};
use kinhin_core::command::Command;
use kinhin_domain::HostOs;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::{
    Check, PrepareError, Request, RunFolder, Sandbox, SandboxHost, SandboxPolicy, SelfCheckError, Tools, Wishes,
    install_command, text,
};
use crate::tasks::random_id;

/// Stands for the folder of a run.
const RUN: &str = "/<run>";

/// What a sandboxed task may do under one `profile`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ProfileReach {
    /// The profile.
    pub profile: SandboxProfile,
    /// The folders that it can write. `<run>` stands for the folder of the run, `~` for the home folder.
    pub writable: Vec<String>,
    /// The outermost folders that it cannot read, written the same way. The folders of other runs are not named.
    pub unreadable: Vec<String>,
    /// The hosts that it reaches without `network`.
    pub hosts: Vec<String>,
    /// Whether it opens the temporary folder that the programs of the user share.
    pub opens_shared_temp: bool,
}

/// Whether tasks can run in the sandbox here, and what it allows.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SandboxStatus {
    /// What the sandbox needs. When all of it is there, whether it holds.
    pub checks: Vec<Check>,
    /// The command that installs what is missing. `None` when nothing is, and where there is no sandbox.
    pub install_command: Option<&'static str>,
    /// The profiles that a task can choose here. `None` where there is no sandbox.
    pub profiles: Option<Vec<ProfileReach>>,
    /// Whether a task may run in the sandbox as the user themselves. Only a Mac asks an administrator for that. `None`
    /// where there is no sandbox.
    pub own_user_allowed: Option<bool>,
}

impl SandboxStatus {
    /// Whether a sandboxed task can run here now.
    #[must_use]
    pub fn is_usable(&self) -> bool {
        self.checks.iter().all(|check| check.is_ok)
    }
}

impl Sandbox {
    /// Looks whether the sandbox can be used here, and tries it when all it needs is there. That takes about half a second.
    pub async fn status(&self) -> SandboxStatus {
        let (mut checks, tools) = self.requirements().await;
        if let Some(tools) = tools {
            let tried = self.try_out(&tools).await;
            checks.push(Check::new("self-check", tried.map(|()| "the sandbox holds".to_owned())));
        }
        let host = SandboxHost {
            os: self.system,
            home: text(&self.home),
            support_directory: text(&self.support),
            darwin_temp: self.darwin_temp().await,
            is_detached: false,
        };
        let profiles: &[SandboxProfile] = match self.system {
            HostOs::MacOs => &[SandboxProfile::Generic, SandboxProfile::Node, SandboxProfile::Xcode],
            HostOs::Linux => &[SandboxProfile::Generic, SandboxProfile::Node],
            HostOs::Windows => &[],
        };
        let is_known = self.system != HostOs::Windows;
        let needs_install = checks.iter().any(Check::needs_install);
        SandboxStatus {
            checks,
            install_command: needs_install.then(|| install_command(self.system)),
            profiles: is_known.then(|| {
                profiles
                    .iter()
                    .map(|profile| reach(*profile, &host, &*self.probe))
                    .collect()
            }),
            own_user_allowed: match self.system {
                HostOs::MacOs => Some(!self.is_own_user_off().await),
                HostOs::Linux => Some(true),
                HostOs::Windows => None,
            },
        }
    }

    /// Whether a run would be safe now. It sets one up as every run is, with nothing to do.
    async fn try_out(&self, tools: &Tools) -> Result<(), String> {
        let id = random_id(&*self.os, 8).map_err(|error| error.to_string())?;
        let folder = self.folder(&format!("self-check-{id}"));
        let profile = SandboxProfile::Generic;
        let user = self.mac_user(profile).await.map_err(|problem| problem.describe())?;
        let (sandbox, place, theirs) = (self.clone(), folder.clone(), tools.clone());
        let preparing = spawn_blocking(move || {
            let request = Request {
                profile,
                hosts: &[],
                reads: &[],
                inspect_tls: false,
            };
            sandbox.prepare(&place, &theirs, &user, &request)
        });
        let prepared = preparing.await.map_err(io::Error::from);
        let prepared = prepared.map_err(PrepareError::from).and_then(|prepared| prepared);
        let tried = match prepared {
            Ok(_owner) => {
                self.self_check(&folder, tools, profile, &CancellationToken::new())
                    .await
            }
            Err(error) => Err(SelfCheckError::Fails(error.to_string())),
        };
        let removed = self.clean_up(&folder).await;
        tried.map_err(|error| error.to_string()).and(removed)
    }

    /// The temporary folder that macOS has for this user, or nothing elsewhere.
    pub(super) async fn darwin_temp(&self) -> String {
        if self.system != HostOs::MacOs {
            return String::new();
        }
        let ask = Command::new("/usr/bin/getconf", ["DARWIN_USER_TEMP_DIR"]);
        let answer = self.commands.run(&ask, &CancellationToken::new()).await;
        let answer = answer.map(|result| result.stdout).unwrap_or_default();
        answer.trim().trim_end_matches('/').to_owned()
    }
}

fn reach(profile: SandboxProfile, host: &SandboxHost, probe: &dyn HostProbe) -> ProfileReach {
    let folder = RunFolder::new(RUN, "/tmp");
    let policy = SandboxPolicy::new(profile, &folder, host, &Wishes::default(), probe);
    let marker = folder.outside_marker();
    // macOS reaches these folders by two names.
    let is_in = |path: &str, outer: &String| {
        let outer = format!("{outer}/");
        path.starts_with(&outer) || format!("/private{path}").starts_with(&outer)
    };
    let outermost = policy.unreadable.iter().filter(|path| {
        let is_inner = policy.unreadable.iter().any(|outer| is_in(path, outer));
        **path != marker && !is_inner
    });
    let show = |path: &String| match (path.strip_prefix(&host.home), path.strip_prefix(RUN)) {
        (_, Some(rest)) => format!("<run>{rest}"),
        // What is in it is not listed: it is closed with it.
        (Some(""), _) => "~".to_owned(),
        _ => path.clone(),
    };
    ProfileReach {
        profile,
        writable: policy.writable.iter().map(show).collect(),
        unreadable: outermost.map(show).collect(),
        hosts: policy.hosts.clone(),
        opens_shared_temp: profile == SandboxProfile::Xcode,
    }
}
