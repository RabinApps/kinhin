//! What a shell of the user of one run reads from its standard input. `SandboxUserScripts.run`.
//!
//! The daemon cannot write in the home of that user, so the shell makes the files of the run. Every value is in this text: none
//! is an argument or a variable of a process outside of the sandbox, where every user can read it.

use std::collections::BTreeMap;

use kinhin_config::{ReadRules, SandboxProfile, expand_home};
use kinhin_domain::{HostOs, Secret};

use super::super::launch::{MARKER, Script};
use super::super::self_check::{HOLDS, mac_script, planted};
use super::super::{Identity, RunFolder, Sandbox, SandboxHost, SandboxPolicy, Tools, Wishes, seatbelt, settings, text};
use super::ephemeral::PerTaskUser;
use super::layout::{PROGRAM, USERS_ROOT};
use super::sudoers::SHELL;
use crate::tasks::{SandboxProblem, quoted};

/// One run as its own user.
pub(crate) struct UserRun<'a> {
    pub(crate) user: &'a PerTaskUser,
    pub(crate) tools: &'a Tools,
    pub(crate) profile: SandboxProfile,
    pub(crate) hosts: &'a [String],
    /// Those that [`reads`](Self::reads) opens.
    pub(crate) reads: &'a [String],
    pub(crate) inspect_tls: bool,
    pub(crate) environment: &'a BTreeMap<String, Secret<String>>,
    pub(crate) secrets: &'a BTreeMap<String, Secret<String>>,
    pub(crate) command: &'a str,
}

/// The shell reads all of it before it runs any, so a program that reads the standard input gets nothing of it.
fn program(lines: &[String]) -> String {
    format!("{{\n{}\n}} </dev/null\n", lines.join("\n"))
}

/// A mistake about who runs it must not touch the files of anybody.
fn guard(user: &PerTaskUser) -> [String; 3] {
    [
        format!(
            "[ \"$(/usr/bin/id -u)\" = {} ] || {{ echo 'kinhin: not the user of this run' >&2; exit 97; }}",
            user.id
        ),
        "cd / || exit 96".to_owned(),
        // `sudo` was started without any variable.
        "export PATH=/usr/bin:/bin:/usr/sbin:/sbin".to_owned(),
    ]
}

impl UserRun<'_> {
    /// The folder of the run, in the home of its user.
    fn folder(&self) -> RunFolder {
        RunFolder::new(&format!("{}/run", self.user.home), "/tmp")
    }

    /// Where the task writes, as a word of the shell.
    pub(crate) fn work(user: &PerTaskUser) -> String {
        quoted(&format!("{}/run/work", user.home))
    }

    /// `script` as the user of a run.
    pub(crate) fn as_user(user: &PerTaskUser, script: String) -> String {
        let mut lines = guard(user).to_vec();
        lines.push(script);
        program(&lines)
    }

    /// The paths of `allow_read` that are open to the task, and those that stay closed. `~` is the home of the person, and
    /// the refusals are about their keys.
    pub(crate) fn reads(sandbox: &Sandbox, wanted: &[String]) -> (Vec<String>, Vec<String>) {
        let (home, support) = (text(&sandbox.home), text(&sandbox.support));
        let rules = ReadRules {
            os: HostOs::MacOs,
            home: &home,
            support_directory: &support,
            probe: &*sandbox.probe,
        };
        let wanted = wanted.iter().map(|path| expand_home(path, &home));
        wanted.partition(|path| rules.refusal(path).is_none())
    }

    /// The whole script.
    ///
    /// The first shell only gives `launchd` up. What becomes of it reads the rest, looks whether `launchd` still answers, makes
    /// the files, and finds out from the inside whether the sandbox holds. Only then does the task run.
    pub(crate) fn script(&self, sandbox: &Sandbox) -> Result<String, SandboxProblem> {
        let (user, folder) = (self.user, self.folder());
        let host = SandboxHost {
            os: HostOs::MacOs,
            home: user.home.clone(),
            support_directory: text(&sandbox.support),
            // Nobody else has that of this user, and no run is given it.
            darwin_temp: String::new(),
            is_detached: true,
        };
        let wishes = Wishes {
            hosts: self.hosts.to_vec(),
            reads: self.reads.to_vec(),
            inspect_tls: self.inspect_tls,
            programs: self.tools.programs().into_iter().map(text).collect(),
            isolated_from: vec![USERS_ROOT.to_owned(), text(&sandbox.home), text(&sandbox.support)],
        };
        let policy = SandboxPolicy::new(self.profile, &folder, &host, &wishes, &*sandbox.probe);
        let identity = Identity::new(&user.name);
        let script = Script {
            profile: self.profile,
            identity: Some(&identity),
            environment: self.environment,
            command: self.command,
        };
        let is_xcode = self.profile == SandboxProfile::Xcode;
        let plain = |path: String, text: String| (path, text, false);
        let mut files = vec![
            plain(folder.outside_marker(), MARKER.to_owned()),
            plain(folder.settings(), settings(&policy, None)?.to_string()),
            plain(folder.check(), mac_script(&folder, true)),
            plain(folder.script(), script.text(&folder, !self.secrets.is_empty())),
            plain(format!("{}/.gitconfig", folder.home()), identity.git_config()),
        ];
        let started = seatbelt::files(&folder, is_xcode, true).into_iter();
        files.extend(started.map(|file| (file.path, file.text, file.is_program)));
        let secrets = self.secrets.iter();
        files
            .extend(secrets.map(|(name, value)| plain(format!("{}/{name}", folder.secrets()), value.expose().clone())));

        let mut lines = vec!["exec 2>&1".to_owned()];
        lines.extend(guard(user));
        lines.push("umask 077".to_owned());
        lines.push(
            "if /bin/launchctl managername >/dev/null 2>&1; then echo 'kinhin: the run can still reach launchd; nothing was \
             run' >&2; exit 98; fi"
                .to_owned(),
        );
        lines.extend(self.reads.iter().map(|path| {
            let why = format!(
                "kinhin: the sandbox user cannot read the allow_read path {path}; it can read no home folder. Move the files, \
                 or use isolation: shared"
            );
            format!("[ -r {} ] || {{ printf '%s\\n' {}; exit 125; }}", quoted(path), quoted(&why))
        }));
        let folders = [
            folder.root().to_owned(),
            folder.work(),
            folder.home(),
            folder.temporary(),
            folder.derived_data(),
            folder.shims(),
            folder.git_template(),
            folder.secrets(),
        ];
        let folders = folders.map(|path| quoted(&path)).join(" ");
        lines.push(format!("/bin/mkdir {folders} || exit 125"));
        for (path, text, is_program) in files {
            let path = quoted(&path);
            lines.push(format!("printf '%s' {} > {path} || exit 125", quoted(&text)));
            lines.extend(is_program.then(|| format!("/bin/chmod 700 {path} || exit 125")));
        }
        let start = |script: &str| {
            let arguments = sandbox.arguments(&folder, self.tools, self.profile, script);
            let words: Vec<_> = arguments.iter().map(|word| quoted(word)).collect();
            format!("/usr/bin/env {}", words.join(" "))
        };
        let fails = "{ echo 'kinhin: the sandbox does not hold, so nothing was run' >&2; exit 98; }";
        lines.push(format!("checked=\"$({} 2>&1)\"", start(&folder.check())));
        lines.push(format!(
            "[ \"$checked\" = {} ] || {{ echo \"$checked\"; {fails}; }}",
            quoted(HOLDS)
        ));
        lines.push(format!("[ ! -e {} ] || {fails}", quoted(&planted(&folder))));
        lines.push(start(&folder.script()));
        lines.push("exit $?".to_owned());

        let detach = [PROGRAM, "sandbox", "detach"].into_iter().chain(SHELL).map(quoted);
        let detach = detach.collect::<Vec<_>>().join(" ");
        let first = [&["exec 2>&1".to_owned()][..], &guard(user)].concat();
        // The first shell reads no further than this line.
        Ok(format!(
            "{}exec {detach} || exit 98\n{}",
            program(&first),
            program(&lines)
        ))
    }
}
