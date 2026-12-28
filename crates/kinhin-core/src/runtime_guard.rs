//! Keeps tests away from the VMs and containers of whoever runs them, as `TestSandbox` does in Swift.
//!
//! In a test the real `tart`, `container` and `docker` look as if they were not installed, and a test that starts one all
//! the same ends at once. One in a temporary folder is a fake that the test made. The tests that need the real ones are
//! ignored, so that they run only when somebody asks for them with `--ignored`; those may use them.
//!
//! cargo-nextest sets `NEXTEST`, which the programs that a test starts inherit. Release builds have none of this.

use std::ffi::OsStr;
use std::path::{Path, PathBuf};
use std::{env, process};

/// The tools that start, stop or delete a VM or container.
const RUNTIMES: [&str; 3] = ["tart", "container", "docker"];
/// Programs that run the one that their arguments name.
const LAUNCHERS: [&str; 2] = ["env", "sudo"];
/// The exit code of a process that wanted to start a real one.
pub const REFUSED: i32 = 70;

/// Call this before starting `program`. It ends this process when that is a real runtime and this is a test.
pub fn check_start(program: &Path, arguments: &[String]) {
    refuse_real(program, arguments, process::exit);
}

/// Calls `end` with the exit code when `program` starts a real runtime. By itself, because on Windows a process that ends
/// this way leaves no record of the lines that it ran.
fn refuse_real<T>(program: &Path, arguments: &[String], end: impl FnOnce(i32) -> T) {
    let started = started(program, arguments);
    if is_hidden(started) {
        eprintln!(
            "kinhin test guard: a test started the real {}. Give it a fake one in a temporary folder, or mark it as \
             ignored when it needs the real one.",
            started.display()
        );
        end(REFUSED);
    }
}

/// Whether `program` must look as if it were not installed.
pub(crate) fn is_hidden(program: &Path) -> bool {
    // The path of a socket has to be short, so some tests have their folder right in `/tmp`.
    is_guarded() && is_real_runtime(program, &[env::temp_dir(), "/tmp".into()])
}

fn is_guarded() -> bool {
    cfg!(debug_assertions) && is_test() && !env::args_os().any(|argument| argument == "--ignored")
}

/// Whether this is a test, or a program that a test of cargo-nextest started.
fn is_test() -> bool {
    env::current_exe().is_ok_and(|program| is_built_as_test(&program)) || env::var_os("NEXTEST").is_some()
}

/// Whether `program` is where cargo puts tests: in the folder `deps`, or with its newer layout in
/// `build/<crate>/<hash>/out`. What it builds to be used is not run from there.
fn is_built_as_test(program: &Path) -> bool {
    let is_called = |level, name| {
        program
            .ancestors()
            .nth(level)
            .is_some_and(|folder| folder.ends_with(name))
    };
    is_called(1, "deps") || (is_called(1, "out") && is_called(4, "build"))
}

/// What runs in the end.
fn started<'a>(program: &'a Path, arguments: &'a [String]) -> &'a Path {
    let is_launcher = program
        .file_name()
        .is_some_and(|name| LAUNCHERS.iter().any(|launcher| name == *launcher));
    let mut words = arguments.iter().filter(|_| is_launcher);
    let named = words.find(|word| !word.starts_with('-') && !word.contains('='));
    named.map_or(program, |named| Path::new(named))
}

/// Whether `program` is a runtime that is there and that no test made in one of the `temporary` folders.
fn is_real_runtime(program: &Path, temporary: &[PathBuf]) -> bool {
    let name = program.file_name().and_then(OsStr::to_str);
    if !name.is_some_and(|name| RUNTIMES.contains(&name.trim_end_matches(".exe"))) {
        return false;
    }
    // One without a folder is looked for in `PATH`.
    if program.is_relative() {
        return true;
    }
    let is_in = |real: &Path, folder: &PathBuf| folder.canonicalize().is_ok_and(|folder| real.starts_with(folder));
    let is_fake = |real: &Path| temporary.iter().any(|folder| is_in(real, folder));
    program.canonicalize().is_ok_and(|real| !is_fake(&real))
}

#[cfg(test)]
mod tests {
    use std::fs;

    use super::*;

    fn words(line: &str) -> Vec<String> {
        line.split(' ').map(str::to_owned).collect()
    }

    #[test]
    fn a_launcher_starts_what_its_arguments_name() {
        let env = Path::new("/usr/bin/env");
        assert_eq!(started(env, &words("-i HOME=/nowhere docker ps")), Path::new("docker"));
        assert_eq!(
            started(Path::new("sudo"), &words("-n /bin/tart list")),
            Path::new("/bin/tart")
        );
        assert_eq!(started(env, &[]), env);
        // Its arguments are not programs.
        assert_eq!(started(Path::new("/bin/ls"), &words("docker")), Path::new("/bin/ls"));
    }

    #[test]
    fn a_test_is_known_by_its_folder() {
        for (program, expected) in [
            ("/w/target/debug/deps/kinhin_core-1f", true),
            ("/w/target/debug/build/kinhin-core/1f/out/kinhin_core-1f", true),
            ("/w/target/debug/kinhin", false),
            ("/w/out/kinhin", false),
            ("kinhin", false),
        ] {
            assert_eq!(is_built_as_test(Path::new(program)), expected, "{program}");
        }
    }

    #[test]
    fn a_real_one_ends_the_process() {
        let ended_with = |program: &str| {
            let mut code = None;
            refuse_real(Path::new(program), &[], |refused| code = Some(refused));
            code
        };
        assert_eq!(ended_with("docker"), Some(REFUSED));
        assert_eq!(ended_with("git"), None);
    }

    #[test]
    fn only_a_runtime_that_no_test_made_is_real() {
        let folder = tempfile::tempdir().unwrap();
        let place = |name: &str| {
            let path = folder.path().join(name);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(&path, "").unwrap();
            path
        };
        let temporary = [folder.path().join("missing"), folder.path().join("temporary")];
        assert!(!is_real_runtime(&place("temporary/bin/docker"), &temporary));
        assert!(is_real_runtime(&place("installed/docker"), &temporary));
        assert!(is_real_runtime(&place("installed/container.exe"), &temporary));
        assert!(!is_real_runtime(&place("installed/git"), &temporary));
        assert!(!is_real_runtime(&place("installed/docker.sock"), &temporary));
        assert!(!is_real_runtime(&folder.path().join("missing/tart"), &temporary));
        // The shell would find the installed one.
        assert!(is_real_runtime(Path::new("tart"), &temporary));
        assert!(!is_real_runtime(Path::new("/"), &temporary));
    }
}
