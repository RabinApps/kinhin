//! What the suites run in a guest. Each script runs with `bash`, which is that of 2007 on macOS, and quotes what it is given.
//! Nothing comes from the network unless the suite is about that. `BenchmarkScripts.swift`.

use std::fmt::Write;

use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use kinhin_config::ToolchainPlatform;

/// Comes before the bytes that a script moved, where only the guest knows how many.
const BYTES: &str = "KINHIN_BENCH_BYTES=";
/// A script ends with this when it cannot run here. The last line that it prints says why.
pub(super) const CANNOT_RUN: i32 = 77;
/// The variable with the folder that the scripts work in. On the machine itself it is set from outside.
pub(super) const FOLDER: &str = "KINHIN_BENCH_FOLDER";
/// How long a line of base64 is.
const LINE: usize = 76;

pub(super) const TAR_GZIP: &str = "rm -f tree.tgz && tar -czf tree.tgz -C tree .";
pub(super) const UNTAR: &str = "rm -rf untar && mkdir untar && tar -xzf tree.tgz -C untar";
pub(super) const HASH_TREE: &str = include_str!("scripts/hash-tree.sh");
pub(super) const GIT_COMMIT: &str = include_str!("scripts/git-commit.sh");
pub(super) const HAS_SWIFT: &str = "command -v swift >/dev/null 2>&1";
pub(super) const SWIFT_BUILD: &str = "cd swiftpkg && swift build 2>&1 | tail -n 20";
pub(super) const XCODE_VERSION: &str = "xcodebuild -version";
pub(super) const DISK_READ: &str = "dd if=blob.bin of=/dev/null bs=1048576 2>/dev/null";
pub(super) const HASH_BLOB: &str = include_str!("scripts/hash-blob.sh");
pub(super) const FREE_DISK: &str = r#"df -k "$HOME" | awk 'NR==2 {print $4}'"#;

fn encoded(bytes: &[u8]) -> String {
    let text = STANDARD.encode(bytes);
    let mut lines = String::new();
    for (index, character) in text.chars().enumerate() {
        if index > 0 && index % LINE == 0 {
            lines.push('\n');
        }
        lines.push(character);
    }
    lines
}

/// `script` as a file that runs without input. It arrives on the input of the shell, and a program in it that reads that, as
/// `brew install` does, would take the lines after it: they would never run, and the script would still succeed.
/// `isolatingStdin`
pub(super) fn apart_from_input(script: &str) -> String {
    include_str!("scripts/apart.sh").replace("__PAYLOAD__", &encoded(script.as_bytes()))
}

/// What comes before every script: it stops at the first failure, finds the tools that a login over SSH does not, and is in
/// the folder of the benchmark.
pub(super) const fn prelude(platform: ToolchainPlatform) -> &'static str {
    match platform {
        ToolchainPlatform::MacOs => include_str!("scripts/prelude-macos.sh"),
        ToolchainPlatform::Linux => include_str!("scripts/prelude-linux.sh"),
    }
}

/// Files of 4 MB that no compression makes smaller.
pub(super) fn create_tree(megabytes: u32) -> String {
    include_str!("scripts/create-tree.sh").replace("__FILES__", &(megabytes / 4).to_string())
}

pub(super) fn git_setup(files: u32) -> String {
    include_str!("scripts/git-setup.sh").replace("__FILES__", &files.to_string())
}

/// A Swift package in `folder` with `files` sources.
fn swift_package(folder: &str, files: u32) -> String {
    let mut script = include_str!("scripts/swift-package.sh").replace("__FOLDER__", folder);
    for index in 0..files {
        let file = include_str!("scripts/swift-source.sh").replace("__FOLDER__", folder);
        script += &file.replace("__INDEX__", &index.to_string());
    }
    script
}

pub(super) fn swift_setup(files: u32) -> String {
    format!("rm -rf swiftpkg\n{}", swift_package("swiftpkg", files))
}

pub(super) fn xcode_setup(files: u32) -> String {
    format!("rm -rf xcodepkg dd\n{}", swift_package("xcodepkg", files))
}

/// Builds that package from the start, or after a change in one of its files.
pub(super) fn xcode_build(is_incremental: bool) -> String {
    let before = if is_incremental {
        "echo '// touched by kinhin bench' >> Sources/BenchLib/Gen0.swift"
    } else {
        "rm -rf ../dd"
    };
    include_str!("scripts/xcode-build.sh").replace("__BEFORE__", before)
}

/// Unpacks an archive of `tar` into `project`. The `tar` of the guest writes nothing outside that folder.
pub(super) fn project_upload(archive: &[u8]) -> String {
    include_str!("scripts/project-upload.sh").replace("__ARCHIVE__", &encoded(archive))
}

/// Builds that project with the first scheme that it has.
pub(super) fn project_build(is_incremental: bool) -> String {
    let before = if is_incremental {
        include_str!("scripts/project-touch.sh")
    } else {
        "rm -rf ../dd"
    };
    include_str!("scripts/project-build.sh").replace("__BEFORE__", before.trim_end())
}

pub(super) fn disk_write(megabytes: u32) -> String {
    format!("rm -f blob.bin && dd if=/dev/zero of=blob.bin bs=1048576 count={megabytes} 2>/dev/null && sync")
}

pub(super) fn cpu_setup(megabytes: u32) -> String {
    let bytes = u64::from(megabytes) * 1_048_576;
    format!("rm -f rand.bin && head -c {bytes} /dev/urandom > rand.bin")
}

/// Compresses on every processor, and says how much that was.
pub(super) fn cpu_gzip(megabytes: u32) -> String {
    include_str!("scripts/cpu-gzip.sh").replace("__MEGABYTES__", &megabytes.to_string())
}

/// `url` was checked. Git itself is told once more which protocols it may use.
pub(super) fn git_clone(url: &str) -> String {
    let limits = "GIT_TERMINAL_PROMPT=0 GIT_ALLOW_PROTOCOL=https:ssh:git";
    let url = quote(url);
    format!("rm -rf clone && {limits} git clone -q --depth 1 -- {url} clone")
}

/// `value` as one word of a shell.
fn quote(value: &str) -> String {
    format!("'{}'", value.replace('\'', r"'\''"))
}

/// Installs Debian packages, unless the first of them is there. `a|b` is the first of these that the guest knows.
pub(super) fn guest_packages(packages: &[&str], needs_sudo: bool) -> String {
    let mut words = String::new();
    for package in packages {
        let names: Vec<String> = package.split('|').map(quote).collect();
        let names = names.join(" ");
        // Writing to a string cannot fail.
        let _ = if package.contains('|') {
            write!(words, " \"$(pick {names})\"")
        } else {
            write!(words, " {names}")
        };
    }
    let first = packages.first().copied().unwrap_or_default();
    include_str!("scripts/guest-packages.sh")
        .replace("__FIRST__", &quote(first))
        .replace("__SUDO__", if needs_sudo { "sudo " } else { "" })
        .replace(" __PACKAGES__", &words)
}

/// The last line of `text` that is not empty.
pub(super) fn last_line(text: &str) -> Option<String> {
    let mut lines = text.lines().map(str::trim).filter(|line| !line.is_empty());
    lines.next_back().map(str::to_owned)
}

/// How many bytes a script says it moved.
pub(super) fn reported_bytes(output: &str) -> Option<f64> {
    let count = output.lines().rev().find_map(|line| line.strip_prefix(BYTES))?;
    count.trim().parse().ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    // BenchmarkScriptsTests
    #[test]
    fn what_is_given_to_a_script_is_one_word_of_it() {
        assert!(git_clone("https://x/';id;'").contains(r"-- 'https://x/'\'';id;'\''' clone"));
        let packages = guest_packages(&["libfoo-dev|libfoo2-dev", "make"], false);
        assert!(packages.contains(r#"install -y --no-install-recommends "$(pick 'libfoo-dev' 'libfoo2-dev')" 'make'"#));
        assert!(!packages.contains("sudo"));
        let all = [
            packages,
            create_tree(64),
            git_setup(3),
            swift_setup(2),
            xcode_setup(2),
            xcode_build(true),
            cpu_gzip(32),
            project_build(true),
            project_build(false),
            project_upload(b"x"),
            apart_from_input("x"),
        ];
        for name in [
            "__FILES__",
            "__FOLDER__",
            "__INDEX__",
            "__BEFORE__",
            "__MEGABYTES__",
            "__PAYLOAD__",
        ] {
            assert!(all.iter().all(|script| !script.contains(name)), "{name}");
        }
    }

    #[test]
    fn long_scripts_are_sent_in_lines() {
        let sent = apart_from_input(&"x".repeat(200));
        assert!(sent.contains(&"eHh4".repeat(19)));
        assert!(!sent.contains(&"eHh4".repeat(20)));
    }

    #[test]
    fn a_script_can_say_how_much_it_moved() {
        let printed = "a\nKINHIN_BENCH_BYTES=1\nKINHIN_BENCH_BYTES=20 \nb";
        assert_eq!(reported_bytes(printed), Some(20.0));
        assert_eq!(reported_bytes("KINHIN_BENCH_BYTES=x"), None);
        assert_eq!((reported_bytes(""), last_line(" \n")), (None, None));
    }
}
