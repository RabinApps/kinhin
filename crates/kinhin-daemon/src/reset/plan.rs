//! What a reset is going to remove, in words. `ResetScope` and `ResetPlan`.

use std::path::PathBuf;

use kinhin_core::paths::Platform;
use kinhin_domain::counted;

/// How much a reset removes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ResetScope {
    /// The config, the tokens, the logs and the state.
    Config,
    /// The daemon, and with it the instances of the fleet.
    Daemon,
    /// The sandbox users of a Mac.
    Sandbox,
    /// All of it, and the toolchain cache.
    All,
}

impl ResetScope {
    /// Those that a system has, in the order of the menu.
    #[must_use]
    pub const fn offered(platform: Platform) -> &'static [Self] {
        match platform {
            Platform::MacOs => &[Self::Config, Self::Daemon, Self::Sandbox, Self::All],
            Platform::Linux | Platform::Windows => &[Self::Config, Self::Daemon, Self::All],
        }
    }

    /// The scope called `name` on the command line, also one that is not offered: its refusal says what to do instead.
    #[must_use]
    pub fn named(name: &str) -> Option<Self> {
        let mut scopes = Self::offered(Platform::MacOs).iter().copied();
        scopes.find(|scope| scope.as_str() == name)
    }

    /// Its name on the command line.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Config => "config",
            Self::Daemon => "daemon",
            Self::Sandbox => "sandbox",
            Self::All => "all",
        }
    }

    /// Its name for a person.
    #[must_use]
    pub const fn label(self) -> &'static str {
        match self {
            Self::Config => "Config & credentials",
            Self::Daemon => "Daemon",
            Self::Sandbox => "Sandbox users",
            Self::All => "Everything",
        }
    }

    /// What it does, in one line.
    #[must_use]
    pub const fn summary(self) -> &'static str {
        match self {
            Self::Config => {
                "Stop the fleet and delete the config file, every stored token, logs and local state. The toolchain cache \
                 and the daemon are kept."
            }
            Self::Daemon => {
                "Stop the fleet and remove the background daemon. Everything else is kept; `kinhin daemon install` \
                 reinstalls it."
            }
            Self::Sandbox => {
                "Remove the kinhin sandbox users (_kinhinsb*) and their home directories under \
                 /private/var/kinhin-sandbox. Everything else is kept; `kinhin sandbox setup` recreates them."
            }
            Self::All => {
                "A factory reset: config, tokens, logs, state, the daemon, the toolchain cache, the images of \
                 VMs that kinhin made, and the kinhin sandbox users of a Mac."
            }
        }
    }

    pub(super) const fn includes_config(self) -> bool {
        matches!(self, Self::Config | Self::All)
    }

    pub(super) const fn includes_daemon(self) -> bool {
        matches!(self, Self::Daemon | Self::All)
    }
}

/// What a reset will remove. [`describe`](Self::describe) is what the user has to see first.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ResetPlan {
    /// How much it is.
    pub scope: ResetScope,
    pub(super) platform: Platform,
    pub(super) support: PathBuf,
    pub(super) config_files: Vec<PathBuf>,
    /// The names of the accounts with a token.
    pub(super) tokens: Vec<String>,
    /// Why nobody knows them. The reset tries to remove them all the same.
    pub(super) token_problem: Option<String>,
    pub(super) is_daemon_alive: bool,
    /// How many jobs its fleet runs.
    pub(super) running_jobs: usize,
    /// What the service of the daemon is called, if it goes.
    pub(super) service: Option<&'static str>,
    /// Whether the sandbox users go.
    pub(super) has_sandbox_users: bool,
    /// The images of VMs that kinhin made.
    pub(super) images: Vec<String>,
    pub(super) cache_bytes: Option<u64>,
    /// Why nobody knows which `tart` the fleet used.
    pub(super) config_error: Option<String>,
    /// What this version cannot remove.
    pub(super) problems: Vec<String>,
}

impl ResetPlan {
    pub(super) const fn new(scope: ResetScope, platform: Platform, support: PathBuf) -> Self {
        Self {
            scope,
            platform,
            support,
            config_files: Vec::new(),
            tokens: Vec::new(),
            token_problem: None,
            is_daemon_alive: false,
            running_jobs: 0,
            service: None,
            has_sandbox_users: false,
            images: Vec::new(),
            cache_bytes: None,
            config_error: None,
            problems: Vec::new(),
        }
    }

    /// The text to confirm. The app reads it too: a line that starts with `note: ` or `warning: ` or is in brackets says
    /// something about the reset, and every other one what goes.
    #[must_use]
    pub fn describe(&self) -> String {
        let mut lines = vec![format!("kinhin reset — {}", self.scope.label())];
        let mut say = |text: String| lines.push(format!("  {text}"));
        if self.is_daemon_alive {
            // Also without a job: one can start before the user has answered.
            let jobs = match self.running_jobs {
                0 => "a job that runs by then ends with it".to_owned(),
                count => format!("{} with it", counted(count, "running job ends", "running jobs end")),
            };
            say(format!("stop the fleet (the running daemon): {jobs}"));
        }
        if let Some(service) = self.service {
            say(format!("remove the daemon {service}"));
        }
        if self.has_sandbox_users {
            let text = "remove the kinhin sandbox users (_kinhinsb*) and their home directories, as an administrator";
            say(text.to_owned());
        }
        if !self.images.is_empty() {
            let images = counted(self.images.len(), "image of VMs", "images of VMs");
            say(format!("remove {images}: {}", self.images.join(", ")));
        }
        if let Some(bytes) = self.cache_bytes {
            say(format!("removing the toolchain cache ({})", size_text(bytes)));
        }
        match self.scope {
            ResetScope::All => say(format!("empty {}", self.support.display())),
            ResetScope::Config => {
                for file in &self.config_files {
                    say(format!("delete {}", file.display()));
                }
                let [logs, state] = ["logs", "state"].map(|name| self.support.join(name));
                say(format!("delete {} and {}", logs.display(), state.display()));
                say("(the daemon and the toolchain cache are kept)".to_owned());
            }
            ResetScope::Daemon | ResetScope::Sandbox => {}
        }
        if !self.tokens.is_empty() {
            let tokens = self.counted_tokens(self.tokens.len());
            say(format!("delete {tokens}: {}", self.tokens.join(", ")));
        }
        if self.scope == ResetScope::Config && self.is_daemon_alive {
            say("note: the daemon goes on without a fleet and waits for a new setup".to_owned());
        }
        if let Some(why) = &self.config_error {
            say(format!(
                "note: the config could not be read ({why}) — the tart path comes from the defaults"
            ));
        }
        for problem in self.problems.iter().chain(&self.token_problem) {
            say(format!("warning: {problem}"));
        }
        say("this cannot be undone".to_owned());
        lines.join("\n")
    }

    /// What there is to say when the user did not see [`describe`](Self::describe), beside what is left behind.
    #[must_use]
    pub fn notes(&self) -> Vec<String> {
        let jobs = (self.running_jobs > 0).then(|| {
            let jobs = counted(self.running_jobs, "running job ends", "running jobs end");
            format!("{jobs} with the fleet")
        });
        let config = self.config_error.as_ref();
        let config =
            config.map(|why| format!("the config could not be read ({why}); the tart path came from the defaults"));
        jobs.into_iter().chain(config).collect()
    }

    /// What to say when no token is left and the store removed `count`. It may have found none because its file was
    /// deleted with the folder.
    pub(super) fn tokens_gone(&self, count: usize) -> String {
        match count.max(self.tokens.len()) {
            0 => "no stored tokens found".to_owned(),
            count => format!("removed {}", self.counted_tokens(count)),
        }
    }

    pub(super) fn counted_tokens(&self, count: usize) -> String {
        match self.platform {
            Platform::MacOs => counted(count, "keychain token", "keychain tokens"),
            Platform::Linux | Platform::Windows => counted(count, "stored token", "stored tokens"),
        }
    }
}

/// As the Finder writes it: `512 bytes`, `4 KB`, `1.5 MB`, `2.25 GB`.
fn size_text(bytes: u64) -> String {
    let rounded = |unit: u64| bytes.saturating_add(unit / 2) / unit;
    let (kilobytes, tenths, hundredths) = (rounded(1_000), rounded(100_000), rounded(10_000_000));
    if bytes < 1_000 {
        format!("{bytes} bytes")
    } else if kilobytes < 1_000 {
        format!("{kilobytes} KB")
    } else if tenths < 10_000 {
        format!("{} MB", decimal(tenths / 10, tenths % 10, 1))
    } else {
        format!("{} GB", decimal(hundredths / 100, hundredths % 100, 2))
    }
}

/// `whole` and what follows the point, without the zeros at the end.
fn decimal(whole: u64, rest: u64, digits: usize) -> String {
    let text = format!("{whole}.{rest:0digits$}");
    text.trim_end_matches('0').trim_end_matches('.').to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sizes_are_for_people() {
        for (bytes, text) in [
            (1, "1 bytes"),
            (999, "999 bytes"),
            (1_000, "1 KB"),
            (999_400, "999 KB"),
            (999_600, "1 MB"),
            (1_540_000, "1.5 MB"),
            (20_000_000, "20 MB"),
            (2_250_000_000, "2.25 GB"),
            (100_000_000_000, "100 GB"),
        ] {
            assert_eq!(size_text(bytes), text);
        }
    }

    /// `ResetEverythingTests.testDescribe…`
    #[test]
    fn a_token_is_called_what_its_system_calls_it() {
        let noun = |platform| ResetPlan::new(ResetScope::All, platform, PathBuf::new()).counted_tokens(1);
        assert_eq!(
            [Platform::MacOs, Platform::Linux, Platform::Windows].map(noun),
            ["1 keychain token", "1 stored token", "1 stored token"]
        );
    }

    #[test]
    fn a_plan_says_all_of_it() {
        let mut plan = ResetPlan::new(ResetScope::All, Platform::MacOs, "/kinhin".into());
        plan.is_daemon_alive = true;
        plan.running_jobs = 2;
        plan.service = Some("LaunchAgent (com.kinhin.daemon)");
        plan.has_sandbox_users = true;
        plan.cache_bytes = Some(4_000);
        plan.tokens = vec!["github".to_owned(), "gitea:work".to_owned()];
        plan.config_error = Some("bad".to_owned());
        plan.problems = vec!["VMs stay".to_owned()];
        plan.token_problem = Some("locked".to_owned());
        let expected = "kinhin reset — Everything
  stop the fleet (the running daemon): 2 running jobs end with it
  remove the daemon LaunchAgent (com.kinhin.daemon)
  remove the kinhin sandbox users (_kinhinsb*) and their home directories, as an administrator
  removing the toolchain cache (4 KB)
  empty /kinhin
  delete 2 keychain tokens: github, gitea:work
  note: the config could not be read (bad) — the tart path comes from the defaults
  warning: VMs stay
  warning: locked
  this cannot be undone";
        assert_eq!(plan.describe(), expected);
        assert_eq!(plan.tokens_gone(0), "removed 2 keychain tokens");
        assert_eq!(plan.tokens_gone(3), "removed 3 keychain tokens");
    }

    #[test]
    fn every_scope_has_its_words() {
        assert_eq!(ResetScope::named("vms"), None);
        for name in ["config", "daemon", "sandbox", "all"] {
            let scope = ResetScope::named(name).unwrap();
            assert_eq!(scope.as_str(), name);
            assert!(!scope.summary().is_empty());
            let plan = ResetPlan::new(scope, Platform::Linux, "/kinhin".into());
            let text = plan.describe();
            assert!(
                text.starts_with(&format!("kinhin reset — {}\n", scope.label())),
                "{text}"
            );
            assert!(text.ends_with("  this cannot be undone"), "{text}");
        }
    }
}
