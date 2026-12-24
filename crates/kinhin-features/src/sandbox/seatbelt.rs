//! What a run on a Mac gets besides the settings of `srt`. `SrtLauncher.swift` and `SrtLauncher+Seatbelt.swift`.

use super::RunFolder;
use crate::tasks::quoted;

/// Starts `srt` with one more rule. It needs Node.
const LAUNCHER: &str = include_str!("seatbelt/launch.mjs");

/// Nothing of a run without `launchd` goes on when that still answers. Otherwise the shell becomes its arguments. It asks
/// outside of the sandbox, where `launchctl` is known to answer a process that has a connection.
const LAUNCHD_GUARD: &str = "if /bin/launchctl managername >/dev/null 2>&1; then echo 'kinhin: the run can still reach \
                             launchd; nothing was run' >&2; exit 98; fi; exec \"$@\"";

/// Runs the script in a process group of its own, and ends the whole group when it is told to stop or the script ends. `srt`
/// passes SIGTERM only to its direct child. A process that starts a new session leaves the group and stays in the sandbox.
const SUPERVISOR: &str = r#"set -m
/bin/sh "$1" &
child=$!
stop() {
    kill -TERM -- "-$child" 2>/dev/null
    sleep 1
    kill -KILL -- "-$child" 2>/dev/null
    exit 143
}
trap stop TERM INT HUP
wait "$child"
status=$?
kill -KILL -- "-$child" 2>/dev/null
exit "$status"
"#;

/// A file of a run that the run cannot change.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct RunFile {
    pub(crate) path: String,
    pub(crate) text: String,
    pub(crate) is_program: bool,
}

/// Who a run without `launchd` belongs to. No program can look the account up then.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(crate) struct Identity {
    user: String,
    full_name: String,
    host: String,
}

impl Identity {
    /// Prints what [`parse`](Self::parse) reads: the name of the user, their full name, and that of the machine. The last one
    /// does not ask the network.
    pub(crate) const SCRIPT: &str = "/usr/bin/id -un && /usr/bin/id -F && /bin/hostname";

    /// That of a user of kinhin's own, which has no full name.
    #[cfg(unix)]
    pub(super) fn new(user: &str) -> Self {
        Self {
            user: user.to_owned(),
            full_name: String::new(),
            host: "localhost".to_owned(),
        }
    }

    /// `None` when nobody can tell.
    pub(crate) fn parse(answer: &str) -> Option<Self> {
        let mut lines = answer.lines().map(|line| line.trim().to_owned());
        let user = lines.next().filter(|user| !user.is_empty())?;
        let (full_name, host) = (lines.next(), lines.next().filter(|host| !host.is_empty()));
        Some(Self {
            user,
            full_name: full_name.unwrap_or_default(),
            host: host.unwrap_or("localhost".to_owned()),
        })
    }

    /// The settings of git with the author that git would read from the account.
    pub(super) fn git_config(&self) -> String {
        let value = |text: &str| format!("\"{}\"", text.replace('\\', r"\\").replace('"', "\\\""));
        // git refuses a name with no letter or digit in it.
        let is_name = self.full_name.contains(char::is_alphanumeric);
        let name = if is_name { &self.full_name } else { &self.user };
        let address = format!("{}@{}", self.user, self.host);
        format!("[user]\n\tname = {}\n\temail = {}\n", value(name), value(&address))
    }

    /// Programs that cannot look up the account take these.
    pub(super) fn exports(&self) -> Vec<String> {
        ["USER", "LOGNAME"]
            .map(|name| format!("export {name}={}", quoted(&self.user)))
            .to_vec()
    }
}

/// The files with which a run on a Mac starts. `is_detached` says that a run of Xcode has no `launchd` either.
pub(super) fn files(folder: &RunFolder, is_xcode: bool, is_detached: bool) -> Vec<RunFile> {
    let plain = |path: String, text: &str| RunFile {
        path,
        text: text.to_owned(),
        is_program: false,
    };
    let mut files = vec![
        plain(folder.launcher(), LAUNCHER),
        plain(folder.supervisor(), SUPERVISOR),
    ];
    if is_xcode {
        files.extend(shims(folder, is_detached));
    }
    files
}

/// Stand in for `swift` and `xcodebuild`, early on the `PATH`. Both start a sandbox of their own, which cannot be inside of
/// this one, and keep caches in the real home unless they are told otherwise.
fn shims(folder: &RunFolder, is_detached: bool) -> [RunFile; 2] {
    let built = folder.derived_data();
    let at = |name: &str| quoted(&format!("{built}/{name}"));
    let (cache, config, security) = (at("swiftpm/cache"), at("swiftpm/config"), at("swiftpm/security"));
    let swift = format!(
        r#"#!/bin/sh
case "$1" in
build|test|run|package)
    command="$1"; shift
    exec /usr/bin/swift "$command" --disable-sandbox --cache-path {cache} \
        --config-path {config} --security-path {security} "$@" ;;
*) exec /usr/bin/swift "$@" ;;
esac
"#
    );
    // Without `launchd` it crashes while it looks for devices.
    let devices = if is_detached {
        "-DVTDisableCoreDeviceLocator=YES "
    } else {
        ""
    };
    let (derived, packages) = (quoted(&built), at("SourcePackages"));
    let xcodebuild = format!(
        r#"#!/bin/sh
case " $* " in
*" -scheme "*)
    case " $* " in *" -derivedDataPath "*) ;; *) set -- -derivedDataPath {derived} "$@" ;; esac
    case " $* " in *" -clonedSourcePackagesDirPath "*) ;;
    *) set -- -clonedSourcePackagesDirPath {packages} "$@" ;; esac
    case " $* " in *" -packageCachePath "*) ;;
    *) set -- -packageCachePath {cache} "$@" ;; esac ;;
esac
exec /usr/bin/xcodebuild {devices}-IDEPackageSupportDisableManifestSandbox=1 \
    -IDEPackageSupportDisablePluginExecutionSandbox=1 "$@"
"#
    );
    [("swift", swift), ("xcodebuild", xcodebuild)].map(|(name, text)| RunFile {
        path: format!("{}/{name}", folder.shims()),
        text,
        is_program: true,
    })
}

/// What Xcode needs to know before the variables of the task.
pub(super) fn xcode_exports(folder: &RunFolder) -> Vec<String> {
    let modules = quoted(&format!("{}/ModuleCache", folder.derived_data()));
    vec![
        // Foundation takes the home from the account and not from `HOME`. `xcodebuild` keeps caches and settings there.
        format!("export CFFIXED_USER_HOME={}", quoted(&folder.home())),
        format!("export CLANG_MODULE_CACHE_PATH={modules}"),
        format!("export SWIFTPM_MODULECACHE_OVERRIDE={modules}"),
    ]
}

/// What this program is started with to give `launchd` up and then become the command line that follows. It asks the helper.
pub(super) const WITHOUT_LAUNCHD: [&str; 6] = ["sandbox", "detach", "/bin/sh", "-c", LAUNCHD_GUARD, "sh"];

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_author_of_git_is_the_user() {
        let config = |answer: &str| Identity::parse(answer).map(|identity| identity.git_config());
        let expected = "[user]\n\tname = \"Ann \\\"A\\\" \\\\ B\"\n\temail = \"ann@mac.local\"\n";
        assert_eq!(config("ann\nAnn \"A\" \\ B\nmac.local\n").as_deref(), Some(expected));
        let nameless = "[user]\n\tname = \"ann\"\n\temail = \"ann@localhost\"\n";
        assert_eq!(config("ann\n--\n").as_deref(), Some(nameless));
        assert_eq!(config("ann").as_deref(), Some(nameless));
        assert_eq!([config(""), config("\nAnn\n")], [None, None]);
    }

    #[test]
    fn only_xcode_has_programs_that_stand_in_for_others() {
        let folder = RunFolder::new("/w/r1", "/tmp");
        let names = |is_xcode, is_detached| -> Vec<String> {
            let files = files(&folder, is_xcode, is_detached);
            files.into_iter().map(|file| file.path).collect()
        };
        assert_eq!(names(false, true), ["/w/r1/launch.mjs", "/w/r1/supervise.sh"]);
        assert_eq!(names(true, false)[2..], ["/w/r1/bin/swift", "/w/r1/bin/xcodebuild"]);
        let [swift, attached] = shims(&folder, false);
        assert!(swift.is_program && swift.text.contains("--cache-path '/w/r1/dd/swiftpm/cache'"));
        assert!(!attached.text.contains("CoreDevice"));
        assert!(
            shims(&folder, true)[1]
                .text
                .contains("xcodebuild -DVTDisableCoreDeviceLocator=YES -IDE")
        );
    }

    #[test]
    fn the_launcher_adds_the_rule_or_runs_nothing() {
        for part in [
            "const rules = '(deny ipc-posix-shm*)'",
            "if (at < 0) refuse(",
            "process.exit(97)",
        ] {
            assert!(LAUNCHER.contains(part), "{part}");
        }
    }
}
