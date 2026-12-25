//! A guest user for each runner of a guest that several share, so that one runner's directory, credentials and
//! processes are out of the others' reach. The guest's kernel and network stay shared, so this is weaker than a guest
//! per job.
//!
//! The scripts find out the guest's system themselves, so they also hold the steps for macOS.

use crate::quote::{path_word, shell_quote};
use crate::template::render;

/// The functions the other scripts here call, such as `kinhin_as USER CMD…`, which runs a command as a runner user.
/// Comes first.
pub(crate) const PRELUDE: &str = include_str!("scripts/runner-user/prelude.sh").trim_ascii_end();

/// `runner_sandbox`: defines `kinhin_start USER CMD…`, which is `kinhin_as` in process, mount and IPC namespaces of its
/// own, without capabilities. It stops the script when the guest cannot do that (it needs `CAP_SYS_ADMIN`), or cannot
/// keep the runner users from logging in over SSH, which would put them outside. Follows [`PRELUDE`].
pub(crate) const SANDBOX: &str = include_str!("scripts/runner-user/sandbox.sh").trim_ascii_end();

const CREATE: &str = include_str!("scripts/runner-user/create.sh");
const SUDOERS: &str = include_str!("scripts/runner-user/sudoers.sh");
const TOOLCHAINS: &str = include_str!("scripts/runner-user/toolchains.sh");
const DIRECTORY: &str = include_str!("scripts/runner-user/directory.sh");
const TEMPLATE: &str = include_str!("scripts/runner-user/template.sh");
const TEMPLATE_OR: &str = include_str!("scripts/runner-user/template-or.sh");
const SHARED_COPY: &str = include_str!("scripts/runner-user/shared-copy.sh");
const HAND_OVER: &str = include_str!("scripts/runner-user/hand-over.sh");
const SECRET_FILE: &str = include_str!("scripts/runner-user/secret-file.sh");

/// The directories of one runner. All are plain paths of kinhin's own.
pub(crate) struct Directories<'a> {
    /// Where the agent runs.
    pub(crate) agent: &'a str,
    /// The baked agent, which is copied there unless its program is there already.
    pub(crate) template: Option<Template<'a>>,
    /// Where jobs run, when that is not in the agent's directory.
    pub(crate) work: Option<&'a str>,
}

/// An agent as the image has it. A copy removes what was there first, and a registration that came with it.
#[derive(Clone, Copy)]
pub(crate) struct Template<'a> {
    /// Where it is. `~/` is the home directory of the script's user.
    pub(crate) path: &'a str,
    /// The program in it, which shows that a copy is whole.
    pub(crate) program: &'a str,
    /// What fetches the agent when the image does not have it. Without it the script stops there.
    pub(crate) fallback: Option<&'a str>,
}

/// Copies the program `from` the home directory of the script's user, which no runner user can enter, `to` a place where
/// all of them can run it. Nothing when it is there already. Both are paths as in [`Template`].
pub(crate) fn shared_copy_script(from: &str, to: &str) -> String {
    if from == to {
        return String::new();
    }
    let values = [
        ("from", &*path_word(from)),
        ("contents", &path_word(&format!("{from}/."))),
        ("to", &path_word(to)),
    ];
    render(SHARED_COPY, &values)
}

/// The user of one runner. Its name only has to be unique within the guest.
pub(crate) struct RunnerUser {
    index: usize,
    name: String,
}

impl RunnerUser {
    /// The user of runner `index`, counted from 1.
    pub(crate) fn new(index: usize) -> Self {
        Self {
            index,
            name: format!("kinhin-r{index}"),
        }
    }

    pub(crate) fn name(&self) -> &str {
        &self.name
    }

    /// Counted from 1.
    pub(crate) const fn index(&self) -> usize {
        self.index
    }

    /// The number of the user on macOS, and of its group.
    pub(crate) const fn mac_id(&self) -> usize {
        600 + self.index
    }

    /// Creates the user, unless it is there. `sudo` is `runner_user_sudo`; without it, the entry of an earlier run is
    /// removed.
    pub(crate) fn create_script(&self, sudo: bool) -> String {
        let user = ("user", self.name());
        let index = self.index.to_string();
        let index = ("index", index.as_str());
        let sudoers = if sudo {
            render(SUDOERS, &[user, index])
        } else {
            format!("$kinhin_sudo rm -f /etc/sudoers.d/{}", self.name)
        };
        let id = self.mac_id().to_string();
        render(CREATE, &[user, index, ("id", &id), ("sudoers", &sudoers)])
    }

    /// Gives the user a copy of those toolchains of the script's user that it has none of. Follows [`PRELUDE`], and
    /// `runner_group` is the user's group.
    pub(crate) fn copy_toolchains_script(&self) -> String {
        render(TOOLCHAINS, &[("user", self.name())])
    }

    /// Creates the user, gives it a copy of the baked toolchains and its own cache directories, then makes
    /// `directories` and hands them over. `sudo` is as for [`create_script`](Self::create_script).
    pub(crate) fn set_up_script(&self, directories: &Directories<'_>, sudo: bool) -> String {
        let user = ("user", self.name());
        let mut steps = vec![render(
            DIRECTORY,
            &[
                user,
                ("create_user", &self.create_script(sudo)),
                ("copy_toolchains", &self.copy_toolchains_script()),
            ],
        )];
        let copy = |Template {
                        path,
                        program,
                        fallback,
                    }| {
            let from = path_word(&format!("{path}/."));
            let mut copy = format!("$kinhin_sudo cp -a {from} {}/", shell_quote(directories.agent));
            if let Some(fallback) = fallback {
                copy = render(TEMPLATE_OR, &[("copy", &copy), ("fallback", fallback)]);
            }
            let values = [("directory", directories.agent), ("copy", &copy), ("program", program)];
            render(TEMPLATE, &values)
        };
        steps.extend(directories.template.map(copy));
        let hand_over = |path| render(HAND_OVER, &[user, ("directory", &shell_quote(path))]);
        steps.extend(
            [Some(directories.agent), directories.work]
                .into_iter()
                .flatten()
                .map(hand_over),
        );
        steps.join("\n")
    }

    /// Keeps the others from reading the registration of an agent that keeps it in files.
    pub(crate) fn lock_registration_script(&self) -> String {
        format!(
            "kinhin_as {} chmod 0600 .credentials .credentials_rsaparams .runner 2>/dev/null || true",
            self.name
        )
    }

    /// Hands the user a secret (`quoted_secret`, a shell word) in the file `path`, which only it can read. `sudo` and
    /// `runuser` log their arguments, so those hold the path alone. The user writes the file itself: root would follow a
    /// link that the user left there.
    pub(crate) fn secret_file_script(&self, quoted_secret: &str, path: &str) -> String {
        render(
            SECRET_FILE,
            &[
                ("user", self.name()),
                ("index", &self.index.to_string()),
                ("secret", quoted_secret),
                ("path", &shell_quote(path)),
            ],
        )
    }
}
