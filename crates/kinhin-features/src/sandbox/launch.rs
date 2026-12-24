//! The files and the command line of one run under `srt`. `SrtLauncher.swift`.
//!
//! The command line holds nothing of the task: every user of the machine can read it. What the task sets is in the script,
//! and reaches neither `srt` nor the shell around it, which run outside the sandbox.

use std::collections::BTreeMap;
use std::io;
use std::path::Path;

use kinhin_config::SandboxProfile;
use kinhin_core::command::Command;
use kinhin_core::executable::TRUSTED_DIRECTORIES;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::private_file::{PRIVATE_DIRECTORY_MODE, create_private_directory, write_private_file};
use kinhin_domain::{HostOs, Secret};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::{Identity, RunFolder, Sandbox, SandboxHost, SandboxPolicy, Tools, Wishes, seatbelt, settings, text};
use crate::tasks::{OWNER, SECRETS_VARIABLE, SandboxProblem, quoted, remove_run_folder, volume_of};

/// What a run asks for.
pub(crate) struct Request<'a> {
    pub(crate) profile: SandboxProfile,
    pub(crate) hosts: &'a [String],
    pub(crate) reads: &'a [String],
    pub(crate) inspect_tls: bool,
}

/// What the files say by which a run is told from others.
pub(super) const MARKER: &str = "kinhin";

/// What a Mac tells about the user, before a run starts. Nothing on Linux.
#[derive(Clone, Debug, Default)]
pub(crate) struct MacUser {
    /// The temporary folder that macOS has for them.
    pub(crate) darwin_temp: String,
    /// Who they are, for a run without `launchd`.
    pub(crate) identity: Option<Identity>,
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
    /// Whether a run gives `launchd` up. `xcodebuild` opens no project without it.
    pub(crate) fn detaches(&self, profile: SandboxProfile) -> bool {
        self.system == HostOs::MacOs && profile != SandboxProfile::Xcode
    }

    /// What this machine tells about the user, for a run with `profile`.
    pub(crate) async fn mac_user(&self, profile: SandboxProfile) -> Result<MacUser, SandboxProblem> {
        let darwin_temp = self.darwin_temp().await;
        if !self.detaches(profile) {
            let identity = None;
            return Ok(MacUser { darwin_temp, identity });
        }
        let ask = Command::new("/bin/sh", ["-c", Identity::SCRIPT]);
        let answer = self.commands.run(&ask, &CancellationToken::new()).await;
        let identity = answer.ok().and_then(|answer| Identity::parse(&answer.stdout));
        let detail = "user: this Mac does not tell who runs kinhin".to_owned();
        let identity = Some(identity.ok_or(SandboxProblem::Requirement { detail })?);
        Ok(MacUser { darwin_temp, identity })
    }

    /// Makes the folders of a run, with the settings that say what it may do. It waits for the disk.
    pub(crate) fn prepare(
        &self,
        folder: &RunFolder,
        tools: &Tools,
        user: &MacUser,
        request: &Request<'_>,
    ) -> Result<Prepared, PrepareError> {
        let os = &*self.os;
        let is_mac = self.system == HostOs::MacOs;
        // What an earlier try left must not get to this one.
        self.remove(folder)?;
        create_private_directory(os, Path::new(folder.root()))?;
        // The sweep looks at it for a moment only.
        let owner = FileLock::acquire(os, &Path::new(folder.root()).join(OWNER), IfHeld::Wait)?;
        let built = is_mac.then(|| folder.derived_data());
        let own = [
            folder.work(),
            folder.home(),
            folder.temporary(),
            folder.shims(),
            folder.git_template(),
        ];
        for path in own.into_iter().chain(built) {
            create_private_directory(os, Path::new(&path))?;
        }
        let shim = if let Some(linux) = &tools.linux {
            // It fails when there is one already, so nobody else can have made it.
            os.create_dir(Path::new(folder.sockets()), PRIVATE_DIRECTORY_MODE)?;
            // Without the shared memory and the message queues of other programs, which `srt` leaves open.
            let shim = format!("{}/bwrap", folder.shims());
            let start = format!(
                "#!/bin/sh\nexec {} --unshare-ipc \"$@\"\n",
                quoted(&text(&linux.bubblewrap))
            );
            self.write_program(&shim, &start)?;
            Some(shim)
        } else {
            self.prepare_mac(folder, user, request.profile)?;
            None
        };

        let host = SandboxHost {
            os: self.system,
            home: text(&self.home),
            support_directory: text(&self.support),
            darwin_temp: user.darwin_temp.clone(),
            is_detached: false,
        };
        let wishes = Wishes {
            hosts: request.hosts.to_vec(),
            reads: request.reads.to_vec(),
            inspect_tls: request.inspect_tls,
            programs: tools.programs().into_iter().map(text).collect(),
            isolated_from: vec![text(&self.work)],
        };
        let policy = SandboxPolicy::new(request.profile, folder, &host, &wishes, &*self.probe);
        let settings = settings(&policy, shim.as_deref())?.to_string();
        write_private_file(os, settings.as_bytes(), Path::new(&folder.settings()))?;
        Ok(Prepared {
            refused_reads: policy.refused_reads,
            owner,
        })
    }

    /// What only a run on a Mac has: what starts it, and the file by which its processes are found.
    fn prepare_mac(
        &self,
        folder: &RunFolder,
        user: &MacUser,
        profile: SandboxProfile,
    ) -> Result<(), kinhin_core::Error> {
        let write = |path: String, text: &str| write_private_file(&*self.os, text.as_bytes(), Path::new(&path));
        // The outer one first: a process is of a run when it cannot read that one.
        write(folder.outside_marker(), MARKER)?;
        write(folder.inside_marker(), MARKER)?;
        if let Some(identity) = &user.identity {
            write(format!("{}/.gitconfig", folder.home()), &identity.git_config())?;
        }
        for file in seatbelt::files(folder, profile == SandboxProfile::Xcode, false) {
            if file.is_program {
                self.write_program(&file.path, &file.text)?;
            } else {
                write(file.path, &file.text)?;
            }
        }
        Ok(())
    }

    fn write_program(&self, path: &str, text: &str) -> Result<(), kinhin_core::Error> {
        let path = Path::new(path);
        write_private_file(&*self.os, text.as_bytes(), path)?;
        Ok(self.os.set_mode(path, PRIVATE_DIRECTORY_MODE)?)
    }

    /// Removes all files of a run. Its processes have to be gone.
    pub(crate) fn remove(&self, folder: &RunFolder) -> io::Result<()> {
        // First, also when the rest cannot be removed.
        self.remove_secrets(folder)?;
        remove_run_folder(&*self.os, Path::new(folder.root()), volume_of)
    }

    fn remove_secrets(&self, folder: &RunFolder) -> io::Result<()> {
        for path in [folder.secrets().as_str(), folder.sockets()] {
            match self.os.remove_dir_all(Path::new(path)) {
                Err(error) if error.kind() != io::ErrorKind::NotFound => return Err(error),
                _ => {}
            }
        }
        Ok(())
    }

    /// The command that runs the file `script` in the sandbox of `folder`.
    pub(crate) fn command(&self, folder: &RunFolder, tools: &Tools, profile: SandboxProfile, script: &str) -> Command {
        let env = "/usr/bin/env";
        let arguments = self.arguments(folder, tools, profile, script);
        let command = if self.detaches(profile) {
            // Before anything else, so that `srt`, its proxy and the run all start without a way to `launchd`.
            let first = seatbelt::WITHOUT_LAUNCHD.into_iter().chain([env]).map(str::to_owned);
            Command::new(&self.mac.kinhin, first.chain(arguments))
        } else {
            Command::new(env, arguments)
        };
        Command {
            directory: Some(folder.work().into()),
            ..command
        }
    }

    /// Those of `env`.
    pub(super) fn arguments(
        &self,
        folder: &RunFolder,
        tools: &Tools,
        profile: SandboxProfile,
        script: &str,
    ) -> Vec<String> {
        // Xcode finds what stands in for its programs first.
        let shims = (profile == SandboxProfile::Xcode).then(|| folder.shims());
        let mut path: Vec<String> = shims.into_iter().collect();
        let beside = tools.programs().into_iter().filter(|program| *program != tools.srt);
        let beside = beside.map(|program| text(program.parent().unwrap_or(program)));
        for directory in beside.chain(TRUSTED_DIRECTORIES.iter().map(ToString::to_string)) {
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
        let (start_srt, shell) = if tools.linux.is_some() {
            // For `srt` itself, which sets another one for the command.
            let temporary = format!("TMPDIR={}", folder.sockets());
            (vec![temporary], "/bin/sh".to_owned())
        } else {
            // It takes the same arguments, and adds a rule of ours.
            let launcher = vec![text(&tools.node), folder.launcher()];
            (launcher, format!("/bin/sh {}", quoted(&folder.supervisor())))
        };
        let command = format!(
            "export TMPDIR={}; cd {} && exec {shell} {}",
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
        start.into_iter().chain(inherited).chain(start_srt).chain(srt).collect()
    }

    /// Writes the script of the run, and its secrets.
    pub(crate) fn write_script(
        &self,
        folder: &RunFolder,
        script: &Script<'_>,
        secrets: &BTreeMap<String, Secret<String>>,
    ) -> Result<(), kinhin_core::Error> {
        if !secrets.is_empty() {
            create_private_directory(&*self.os, Path::new(&folder.secrets()))?;
        }
        for (name, value) in secrets {
            let file = format!("{}/{name}", folder.secrets());
            write_private_file(&*self.os, value.expose().as_bytes(), Path::new(&file))?;
        }
        let script = script.text(folder, !secrets.is_empty());
        write_private_file(&*self.os, script.as_bytes(), Path::new(&folder.script()))
    }

    /// Ends what is left of the run in `folder`, and removes its files. When it cannot be ended the files stay, but for the
    /// secrets: on a Mac they are what its processes are found by, the next time.
    pub(crate) async fn clean_up(&self, folder: &RunFolder) -> Result<(), String> {
        let ended = self.reap(folder).await;
        let (sandbox, place, is_over) = (self.clone(), folder.clone(), ended.is_ok());
        let removing = spawn_blocking(move || {
            if is_over {
                sandbox.remove(&place)
            } else {
                sandbox.remove_secrets(&place)
            }
        });
        let removed = removing.await.map_err(io::Error::from).and_then(|removed| removed);
        ended.and(removed.map_err(|error| error.to_string()))
    }
}

/// What runs in the sandbox.
pub(crate) struct Script<'a> {
    pub(crate) profile: SandboxProfile,
    /// Who runs it, when it cannot find out by itself.
    pub(crate) identity: Option<&'a Identity>,
    pub(crate) environment: &'a BTreeMap<String, Secret<String>>,
    pub(crate) command: &'a str,
}

impl Script<'_> {
    pub(crate) fn text(&self, folder: &RunFolder, has_secrets: bool) -> String {
        let export = |name: &str, value: &str| format!("export {name}={}", quoted(value));
        let mut lines = vec![
            "exec 2>&1".to_owned(),
            // In front of the variables of the task, which may set another one.
            export("GIT_TEMPLATE_DIR", &folder.git_template()),
        ];
        if self.profile == SandboxProfile::Xcode {
            lines.extend(seatbelt::xcode_exports(folder));
        }
        lines.extend(self.identity.map(Identity::exports).unwrap_or_default());
        let theirs = self.environment.iter();
        let theirs = theirs.filter(|(name, _)| *name != SECRETS_VARIABLE || !has_secrets);
        lines.extend(theirs.map(|(name, value)| export(name, value.expose())));
        if has_secrets {
            lines.push(export(SECRETS_VARIABLE, &folder.secrets()));
        }
        lines.push(format!("{}\n", self.command));
        lines.join("\n")
    }
}
