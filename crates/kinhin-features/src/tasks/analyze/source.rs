//! The file or folder that the user picked. `TaskSource.swift`.

use std::path::Path;

use kinhin_config::{HostProbe, Machine};
use kinhin_core::Error;
use kinhin_core::os::{FileKind, Os};
use kinhin_core::state_file::read_bounded;

use super::project::ProjectFolder;
use super::shell::SHELL;

/// The largest script that goes into `run`, in KiB.
const LARGEST_SCRIPT: u64 = 64;

/// Why no task can be made of a file or folder.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("cannot build a task from {path}: {problem}")]
pub struct SourceError {
    /// The path that was picked.
    pub path: String,
    /// What is wrong with it.
    pub problem: SourceProblem,
}

/// What is wrong with a file or folder. `TaskSourceProblem.swift`
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum SourceProblem {
    /// Nothing is there.
    #[error("there is no file or folder there")]
    Missing,
    /// It cannot be read.
    #[error("kinhin cannot read it")]
    NotReadable,
    /// It is a pipe, a socket or a device.
    #[error("it is neither a file nor a folder")]
    Special,
    /// Reading it failed. The text of the system.
    #[error("{0}")]
    ReadFailed(String),
    /// It is no small script.
    #[error("the file is larger than {LARGEST_SCRIPT} KiB")]
    TooLarge,
    /// It has a zero byte.
    #[error("the file is binary")]
    Binary,
    /// It is text in another encoding.
    #[error("the file is not UTF-8 text")]
    NotUtf8,
    /// It has nothing but white space.
    #[error("the file is empty")]
    Empty,
}

pub(super) enum Source<'a> {
    Folder(ProjectFolder<'a>),
    Script(String),
}

/// Opens what is at `path`. The user picked that, so it may be a link.
pub(super) fn open<'a>(os: &'a dyn Os, path: &str) -> Result<Source<'a>, SourceError> {
    let opened = find(os, path);
    opened.map_err(|problem| SourceError {
        path: path.to_owned(),
        problem,
    })
}

fn find<'a>(os: &'a dyn Os, path: &str) -> Result<Source<'a>, SourceProblem> {
    let info = os.metadata(Path::new(path)).map_err(|error| match error.kind() {
        std::io::ErrorKind::NotFound => SourceProblem::Missing,
        _ => SourceProblem::NotReadable,
    })?;
    let real = Machine.resolve_links(path);
    if info.kind == FileKind::Directory {
        let folder = ProjectFolder::open(os, Path::new(&real)).map(Source::Folder);
        folder.ok_or(SourceProblem::NotReadable)
    } else {
        script(os, Path::new(&real)).map(Source::Script)
    }
}

fn script(os: &dyn Os, path: &Path) -> Result<String, SourceProblem> {
    let bytes = read_bounded(os, path, LARGEST_SCRIPT * 1024).map_err(unread)?;
    if bytes.contains(&0) {
        return Err(SourceProblem::Binary);
    }
    let text = String::from_utf8(bytes).map_err(|_| SourceProblem::NotUtf8)?;
    if text.trim().is_empty() {
        return Err(SourceProblem::Empty);
    }
    Ok(text)
}

fn unread(error: Error) -> SourceProblem {
    match error {
        Error::TooLarge { .. } | Error::GrewPastLimit { .. } => SourceProblem::TooLarge,
        Error::NotARegularFile => SourceProblem::Special,
        error => SourceProblem::ReadFailed(error.to_string()),
    }
}

/// A name for the task, in the letters that the config takes.
pub(super) fn suggested_name(path: &str, is_folder: bool) -> String {
    let path = Path::new(path);
    let name = if is_folder { path.file_name() } else { path.file_stem() };
    let name = name.unwrap_or_default().to_string_lossy();
    let is_allowed = |c: char| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-');
    let name = name.replace(|c| !is_allowed(c), "-");
    let is_edge = ['-', '.', '_'];
    let name: String = name.trim_start_matches(is_edge).chars().take(64).collect();
    let name = name.trim_end_matches(is_edge);
    if name.is_empty() { "task" } else { name }.to_owned()
}

/// The language that the name of a file stands for.
pub(super) fn language(path: &str) -> Option<&'static str> {
    let extension = Path::new(path).extension()?.to_string_lossy().to_lowercase();
    Some(match extension.as_str() {
        "sh" | "bash" | "zsh" => SHELL,
        "py" => "Python",
        "js" | "mjs" | "cjs" | "jsx" => "JavaScript",
        "ts" | "tsx" => "TypeScript",
        "rb" => "Ruby",
        "go" => "Go",
        "rs" => "Rust",
        "swift" => "Swift",
        "java" => "Java",
        "kt" | "kts" => "Kotlin",
        "php" => "PHP",
        "lua" => "Lua",
        "pl" => "Perl",
        "ex" | "exs" => "Elixir",
        "cs" => "C#",
        "dart" => "Dart",
        "tf" => "Terraform",
        "jl" => "Julia",
        "scala" => "Scala",
        "clj" => "Clojure",
        "zig" => "Zig",
        _ => return None,
    })
}

#[cfg(test)]
mod tests {
    use std::{fs, io};

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    struct Rig {
        disk: TempDir,
        os: FaultyOs,
    }

    impl Rig {
        fn new() -> Self {
            Self {
                disk: TempDir::new().unwrap(),
                os: FaultyOs::new(),
            }
        }

        fn at(&self, name: &str) -> String {
            self.disk.path().join(name).to_str().unwrap().to_owned()
        }

        fn refusal(&self, name: &str) -> String {
            open(&self.os, &self.at(name)).err().unwrap().problem.to_string()
        }
    }

    #[test]
    fn what_does_not_fit_into_a_task_is_refused() {
        let rig = Rig::new();
        let large = vec![b'x'; 64 * 1024 + 1];
        let cases: [(&str, &[u8], &str); 4] = [
            ("large", &large, "the file is larger than 64 KiB"),
            ("binary", &[0, 1], "the file is binary"),
            ("latin", &[0xE9], "the file is not UTF-8 text"),
            ("empty", b" \n", "the file is empty"),
        ];
        for (name, bytes, refusal) in cases {
            fs::write(rig.at(name), bytes).unwrap();
            assert_eq!(rig.refusal(name), refusal);
        }
        let error = open(&rig.os, &rig.at("none")).err().unwrap();
        let expected = format!(
            "cannot build a task from {}: there is no file or folder there",
            rig.at("none")
        );
        assert_eq!(error.to_string(), expected);
    }

    #[test]
    fn what_cannot_be_read_is_refused() {
        let rig = Rig::new();
        fs::write(rig.at("a"), "echo").unwrap();
        rig.os.fail(Call::Metadata, 1, io::ErrorKind::PermissionDenied);
        assert_eq!(rig.refusal("a"), "kinhin cannot read it");
        rig.os.fail(Call::Open, 1, io::ErrorKind::PermissionDenied);
        let refusal = rig.refusal("a");
        assert!(refusal.contains("denied"), "{refusal}");
        // Windows has no such file with a path that a test can make.
        assert_eq!(unread(Error::NotARegularFile), SourceProblem::Special);
    }

    #[cfg(unix)]
    #[test]
    fn a_link_that_was_picked_is_followed_and_a_device_is_not_read() {
        use std::os::unix::fs::symlink;

        let rig = Rig::new();
        fs::create_dir(rig.at("folder")).unwrap();
        fs::write(rig.at("folder/go.mod"), "").unwrap();
        fs::write(rig.at("a"), "echo").unwrap();
        symlink(rig.at("folder"), rig.at("to-folder")).unwrap();
        symlink(rig.at("a"), rig.at("to-a")).unwrap();
        for (path, expected) in [("to-folder", "a folder"), ("to-a", "echo")] {
            let opened = match open(&rig.os, &rig.at(path)).ok().unwrap() {
                Source::Folder(_) => "a folder".to_owned(),
                Source::Script(text) => text,
            };
            assert_eq!(opened, expected);
        }
        symlink("/dev/null", rig.at("device")).unwrap();
        assert_eq!(rig.refusal("device"), "it is neither a file nor a folder");
    }

    #[test]
    fn a_name_has_the_letters_that_the_config_takes() {
        let long = format!("/a/{}-b", "x".repeat(63));
        let cases = [
            ("/a/nightly backup!.sh", false, "nightly-backup"),
            ("/a/web.app", true, "web.app"),
            ("/a/größe.sh", false, "gr--e"),
            ("/", true, "task"),
            ("/a/--.sh", false, "task"),
            (&long, true, &long[3..66]),
        ];
        for (path, is_folder, name) in cases {
            assert_eq!(suggested_name(path, is_folder), name);
        }
    }

    #[test]
    fn the_name_of_a_file_says_its_language() {
        let names = "a.sh a.py a.JS a.ts a.rb a.go a.rs a.swift a.java a.kt a.php a.lua a.pl a.ex a.cs a.dart a.tf a.jl \
                     a.scala a.clj a.zig";
        let languages: Vec<_> = names.split(' ').filter_map(language).collect();
        let expected = "Shell Python JavaScript TypeScript Ruby Go Rust Swift Java Kotlin PHP Lua Perl Elixir C# Dart \
                        Terraform Julia Scala Clojure Zig";
        assert_eq!(languages.join(" "), expected);
        assert_eq!([language("a.txt"), language("a")], [None, None]);
    }
}
