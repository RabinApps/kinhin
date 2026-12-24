//! The files and the command line of one run under `srt`. `SrtLauncher.swift`, for Linux.
//!
//! The command line holds nothing of the task: every user of the machine can read it. What the task sets is in the script,
//! and reaches neither `srt` nor the shell around it, which run outside the sandbox.

use std::collections::BTreeMap;
use std::io;
use std::path::Path;

use kinhin_config::{Machine, SandboxProfile};
use kinhin_core::executable::TRUSTED_DIRECTORIES;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::private_file::{PRIVATE_DIRECTORY_MODE, create_private_directory, write_private_file};
use kinhin_domain::Secret;
use tokio::task::spawn_blocking;

use super::{RunFolder, Sandbox, SandboxHost, SandboxPolicy, Tools, Wishes, settings, text};
use crate::tasks::{OWNER, SECRETS_VARIABLE, SandboxProblem, quoted, remove_run_folder, volume_of};

/// What a run asks for.
pub(crate) struct Request<'a> {
    pub(crate) profile: SandboxProfile,
    pub(crate) hosts: &'a [String],
    pub(crate) reads: &'a [String],
    pub(crate) inspect_tls: bool,
}

/// The folders of a run.
pub(crate) struct Prepared {
    /// The entries of `allow_read` that stay closed.
    pub(crate) refused_reads: Vec<String>,
    /// Tells a sweep that the folder is in use.
    pub(crate) owner: FileLock,
}

/// Why the files of a run are not there.
#[derive(Debug, thiserror::Error)]
pub(crate) enum PrepareError {
    /// The sandbox cannot be set up like this.
    #[error("{}", .0.describe())]
    Refused(SandboxProblem),
    /// The disk is in the way.
    #[error(transparent)]
    Failed(#[from] kinhin_core::Error),
}

impl From<io::Error> for PrepareError {
    fn from(error: io::Error) -> Self {
        Self::Failed(error.into())
    }
}

impl From<SandboxProblem> for PrepareError {
    fn from(problem: SandboxProblem) -> Self {
        Self::Refused(problem)
    }
}

impl Sandbox {
    /// Makes the folders of a run, with the settings that say what it may do. It waits for the disk.
    pub(crate) fn prepare(
        &self,
        folder: &RunFolder,
        tools: &Tools,
        request: &Request<'_>,
    ) -> Result<Prepared, PrepareError> {
        let os = &*self.os;
        // What an earlier try left must not get to this one.
        self.remove(folder)?;
        create_private_directory(os, Path::new(folder.root()))?;
        // The sweep looks at it for a moment only.
        let owner = FileLock::acquire(os, &Path::new(folder.root()).join(OWNER), IfHeld::Wait)?;
        for path in [
            folder.work(),
            folder.home(),
            folder.temporary(),
            folder.shims(),
            folder.git_template(),
        ] {
            create_private_directory(os, Path::new(&path))?;
        }
        // It fails when there is one already, so nobody else can have made it.
        os.create_dir(Path::new(folder.sockets()), PRIVATE_DIRECTORY_MODE)?;
        // Without the shared memory and the message queues of other programs, which `srt` leaves open.
        let shim = format!("{}/bwrap", folder.shims());
        let start = format!(
            "#!/bin/sh\nexec {} --unshare-ipc \"$@\"\n",
            quoted(&text(&tools.bubblewrap))
        );
        write_private_file(os, start.as_bytes(), Path::new(&shim))?;
        os.set_mode(Path::new(&shim), PRIVATE_DIRECTORY_MODE)?;

        let host = SandboxHost {
            os: self.system,
            home: text(&self.home),
            support_directory: text(&self.support),
            darwin_temp: String::new(),
            is_detached: false,
        };
        let wishes = Wishes {
            hosts: request.hosts.to_vec(),
            reads: request.reads.to_vec(),
            inspect_tls: request.inspect_tls,
            // `socat` runs in the sandbox too.
            programs: [&tools.node, &tools.ripgrep, &tools.srt, &tools.socat]
                .map(|path| text(path))
                .to_vec(),
            isolated_from: vec![text(&self.work)],
        };
        let policy = SandboxPolicy::new(request.profile, folder, &host, &wishes, &Machine);
        let settings = settings(&policy, Some(&shim))?.to_string();
        write_private_file(os, settings.as_bytes(), Path::new(&folder.settings()))?;
        Ok(Prepared {
            refused_reads: policy.refused_reads,
            owner,
        })
    }

    /// Removes all files of a run. Its processes have to be gone.
    pub(crate) fn remove(&self, folder: &RunFolder) -> io::Result<()> {
        // First, also when the rest cannot be removed.
        for path in [folder.secrets().as_str(), folder.sockets()] {
            match self.os.remove_dir_all(Path::new(path)) {
                Err(error) if error.kind() != io::ErrorKind::NotFound => return Err(error),
                _ => {}
            }
        }
        remove_run_folder(&*self.os, Path::new(folder.root()), volume_of)
    }

    /// The arguments of `/usr/bin/env` that run the file `script` in the sandbox of `folder`.
    pub(crate) fn arguments(&self, folder: &RunFolder, tools: &Tools, script: &str) -> Vec<String> {
        let mut path: Vec<String> = Vec::new();
        let programs = [&tools.node, &tools.ripgrep, &tools.socat];
        let beside = programs.map(|program| text(program.parent().unwrap_or(program)));
        for directory in beside
            .into_iter()
            .chain(TRUSTED_DIRECTORIES.iter().map(ToString::to_string))
        {
            if !path.contains(&directory) {
                path.push(directory);
            }
        }
        let inherited = SandboxPolicy::ENVIRONMENT
            .into_iter()
            .filter_map(|name| Some(format!("{name}={}", self.environment.get(name)?)));
        let start = [
            "-i".to_owned(),
            format!("HOME={}", folder.home()),
            format!("PATH={}", path.join(":")),
        ];
        // For `srt` itself, which sets another one for the command.
        let temporary = format!("TMPDIR={}", folder.sockets());
        let command = format!(
            "export TMPDIR={}; cd {} && exec /bin/sh {}",
            quoted(&folder.temporary()),
            quoted(&folder.work()),
            quoted(script)
        );
        let srt = [
            text(&tools.srt),
            "--settings".to_owned(),
            folder.settings(),
            "-c".to_owned(),
            command,
        ];
        let arguments = start.into_iter().chain(inherited).chain([temporary]);
        arguments.chain(srt).collect()
    }

    /// Writes the script of the run, and its secrets.
    pub(crate) fn write_script(
        &self,
        folder: &RunFolder,
        environment: &BTreeMap<String, Secret<String>>,
        secrets: &BTreeMap<String, Secret<String>>,
        command: &str,
    ) -> Result<(), kinhin_core::Error> {
        let export = |name: &str, value: &str| format!("export {name}={}", quoted(value));
        let mut lines = vec![
            "exec 2>&1".to_owned(),
            // In front of the variables of the task, which may set another one.
            export("GIT_TEMPLATE_DIR", &folder.git_template()),
        ];
        let theirs = environment
            .iter()
            .filter(|(name, _)| *name != SECRETS_VARIABLE || secrets.is_empty());
        lines.extend(theirs.map(|(name, value)| export(name, value.expose())));
        if !secrets.is_empty() {
            lines.push(export(SECRETS_VARIABLE, &folder.secrets()));
            create_private_directory(&*self.os, Path::new(&folder.secrets()))?;
        }
        for (name, value) in secrets {
            let file = format!("{}/{name}", folder.secrets());
            write_private_file(&*self.os, value.expose().as_bytes(), Path::new(&file))?;
        }
        lines.push(format!("{command}\n"));
        write_private_file(&*self.os, lines.join("\n").as_bytes(), Path::new(&folder.script()))
    }

    /// Ends what is left of the run in `folder`, and removes its files.
    pub(crate) async fn clean_up(&self, folder: &RunFolder) -> Result<(), String> {
        self.reap(folder).await;
        let (sandbox, place) = (self.clone(), folder.clone());
        let removing = spawn_blocking(move || sandbox.remove(&place)).await;
        let removed = removing.map_err(io::Error::from).and_then(|removed| removed);
        removed.map_err(|error| error.to_string())
    }
}
