//! A pipeline file that builds videos on a runner, for each CI system. `VideoFleetPipelines.swift`.
//!
//! Each one runs the published image with `docker run` and keeps what it made as the artifact `kinhin-video`. What somebody
//! types into the form of a run reaches the shell only as environment variables, never as a part of the script.

use std::path::PathBuf;

use super::plan::require_image;
use super::{CiSystem, Repository, VideoError};

/// The file for GitHub, from the project's folder.
pub const WORKFLOW_PATH: &str = ".github/workflows/kinhin-video.yml";

const ACTIONS: &str = include_str!("templates/actions.yml");
const GITLAB: &str = include_str!("templates/gitlab.yml");
const BITBUCKET: &str = include_str!("templates/bitbucket.yml");
const AZURE: &str = include_str!("templates/azure.yml");
const BUILDKITE: &str = include_str!("templates/buildkite.yml");
/// The build itself, for any shell that a runner has.
const BUILD: &str = include_str!("templates/build.sh");
/// The line of a template that it takes the place of.
const BUILD_PLACE: &str = "@BUILD@";

/// What was written, and what is left to do by hand.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PipelineFiles {
    /// The files, the pipeline first.
    pub files: Vec<PathBuf>,
    /// What to do next.
    pub notes: Vec<String>,
}

/// Where the file for `system` goes, from the project's folder.
const fn path(system: CiSystem) -> &'static str {
    match system {
        CiSystem::Github => WORKFLOW_PATH,
        CiSystem::Gitea => ".gitea/workflows/kinhin-video.yml",
        CiSystem::Forgejo => ".forgejo/workflows/kinhin-video.yml",
        CiSystem::Gitlab => ".gitlab/kinhin-video.yml",
        // Bitbucket only runs `bitbucket-pipelines.yml`: this is what to copy into it.
        CiSystem::Bitbucket => ".kinhin/videos/bitbucket-pipelines.kinhin-video.yml",
        CiSystem::Azure => ".azure-pipelines/kinhin-video.yml",
        CiSystem::Buildkite => ".buildkite/kinhin-video.yml",
    }
}

/// A runner of one's own with Linux and Docker, as each system says it.
const fn usual_labels(system: CiSystem) -> &'static str {
    match system {
        CiSystem::Github => "self-hosted,linux",
        CiSystem::Gitea | CiSystem::Forgejo | CiSystem::Gitlab | CiSystem::Azure => "linux",
        CiSystem::Bitbucket => "self.hosted,linux.shell",
        CiSystem::Buildkite => "queue=kinhin",
    }
}

/// Writes the pipeline for `system`, which runs on a runner with the labels `runs_on`. For GitLab it also writes a
/// `.gitlab-ci.yml` that includes it, when there is none.
///
/// # Errors
///
/// When there is such a file already, or the labels or the image are none.
pub fn write_pipeline(
    repository: &Repository,
    system: CiSystem,
    runs_on: Option<&str>,
    image: &str,
) -> Result<PipelineFiles, VideoError> {
    let asked = runs_on.unwrap_or(usual_labels(system));
    let labels = labels(asked).ok_or_else(|| VideoError::InvalidName(format!("--runs-on {asked}")))?;
    require_image(image)?;
    let file = repository.at(path(system));
    repository.write_new(&file, template(system, &labels, image).as_bytes())?;
    let mut written = PipelineFiles {
        files: vec![file],
        notes: Vec::new(),
    };
    if system == CiSystem::Gitlab {
        include(repository, &mut written)?;
    }
    written.notes.push(next_step(system));
    Ok(written)
}

/// Has GitLab run the file.
fn include(repository: &Repository, written: &mut PipelineFiles) -> Result<(), VideoError> {
    let (main, path) = (repository.at(".gitlab-ci.yml"), path(CiSystem::Gitlab));
    if !repository.exists(&main) {
        let text =
            format!("# Written by kinhin video init: the manual kinhin video job.\ninclude:\n  - local: {path}\n");
        repository.write_new(&main, text.as_bytes())?;
        written.files.push(main);
    } else if !repository.read(&main).is_ok_and(|text| text.contains(path)) {
        let note = format!("Add this to .gitlab-ci.yml so the job runs: include: [{{ local: {path} }}]");
        written.notes.push(note);
    }
    Ok(())
}

fn next_step(system: CiSystem) -> String {
    let text = match system {
        CiSystem::Github => "Commit and push it, then run `kinhin video build <name> --on-fleet`.",
        CiSystem::Gitea | CiSystem::Forgejo => {
            "Commit and push it, then run it from the repository's Actions tab (kinhin video > Run workflow)."
        }
        CiSystem::Gitlab => {
            "Commit and push, then run a pipeline by hand (Build > Pipelines > Run pipeline) with VIDEO_PROJECT set."
        }
        CiSystem::Bitbucket => {
            "Copy its kinhin-video entry under pipelines: custom: in bitbucket-pipelines.yml, then run it by hand."
        }
        CiSystem::Azure => {
            "Commit and push it, then create a pipeline from it (Pipelines > New pipeline > Existing YAML file)."
        }
        CiSystem::Buildkite => {
            let start = "Commit and push it, then make a pipeline whose steps are: buildkite-agent pipeline upload";
            return format!("{start} {}", path(system));
        }
    };
    text.to_owned()
}

/// Why kinhin does not start a build on a runner itself for `system`, and how to do it by hand.
#[must_use]
pub fn manual_run_hint(system: CiSystem) -> String {
    let form = "with VIDEO_PROJECT set";
    let start = match system {
        CiSystem::Github | CiSystem::Gitea | CiSystem::Forgejo => {
            "the repository's Actions tab (kinhin video > Run workflow)".to_owned()
        }
        CiSystem::Gitlab => format!("Build > Pipelines > Run pipeline, {form}"),
        CiSystem::Bitbucket => format!("Pipelines > Run pipeline > custom: kinhin-video, {form}"),
        CiSystem::Azure => format!("the pipeline made from {} (Run pipeline)", path(system)),
        CiSystem::Buildkite => format!("a new build of the pipeline that uploads {}", path(system)),
    };
    let name = system.name();
    format!(
        "--on-fleet drives GitHub Actions through gh; this repository uses {name}. Create the pipeline with `kinhin video \
         init --workflow --ci {name}`, start it from {start}, then download its kinhin-video artifact into \
         .kinhin/videos/out (or pass --ci github for a GitHub mirror)"
    )
}

/// The labels in a list with commas, such as `self-hosted,linux` or `queue=kinhin`.
fn labels(list: &str) -> Option<Vec<&str>> {
    let is_allowed = |letter: char| letter.is_alphanumeric() || matches!(letter, '_' | '.' | '-' | '=');
    let labels: Vec<_> = list.split(',').map(str::trim).collect();
    let is_label = |label: &&str| label.starts_with(char::is_alphanumeric) && label.chars().all(is_allowed);
    labels.iter().all(is_label).then_some(labels)
}

fn template(system: CiSystem, labels: &[&str], image: &str) -> String {
    let list = labels.join(", ");
    let (text, list) = match system {
        CiSystem::Github => (actions(false), list),
        CiSystem::Gitea | CiSystem::Forgejo => (actions(true), list),
        CiSystem::Gitlab => (with_build(GITLAB, BUILD), list),
        CiSystem::Bitbucket => (with_build(BITBUCKET, BUILD), list),
        // An agent of kinhin says its labels as capabilities, which have no `-`.
        CiSystem::Azure => (with_build(AZURE, BUILD), list.replace('-', "_")),
        // Buildkite itself would fill in a variable with one `$`, before a shell sees it.
        CiSystem::Buildkite => (with_build(BUILDKITE, &BUILD.replace('$', "$$")), tags(labels)),
    };
    text.replace("@LABELS@", &list).replace("@IMAGE@", image)
}

/// The tags of an agent of Buildkite: `queue=kinhin` says two things, and `linux` that it has that tag.
fn tags(labels: &[&str]) -> String {
    let tag = |label: &&str| {
        let (name, value) = label.split_once('=').unwrap_or((label, "true"));
        format!("{name}: \"{value}\"")
    };
    labels.iter().map(tag).collect::<Vec<_>>().join(", ")
}

/// The workflow of GitHub, or the one for a forge with the same format. That one names the actions with their whole
/// address, whatever that server has a copy of, and takes the version for uploads that such a server understands.
fn actions(is_elsewhere: bool) -> String {
    let checkout = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1";
    let (how, host, upload) = if is_elsewhere {
        (
            "Run it from the repository's Actions tab: kinhin video > Run workflow.",
            "https://github.com/",
            "actions/upload-artifact@c6a3b2bd78b3985e4b2f15397fec357f0fd808de # v3.2.2-node20",
        )
    } else {
        (
            "Run it with: kinhin video build <name> --on-fleet   (or Actions > kinhin video > Run workflow).",
            "",
            "actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2",
        )
    };
    with_build(ACTIONS, "")
        .replace("@HOW@", how)
        .replace("@CHECKOUT@", &format!("{host}{checkout}"))
        .replace("@UPLOAD@", &format!("{host}{upload}"))
}

/// `template` with `script` where its place is, as deep as that. The lines end as in a repository, however Git wrote the
/// sources of kinhin on this system.
fn with_build(template: &str, script: &str) -> String {
    let mut text = String::new();
    for line in template.lines() {
        if let Some(indent) = line.strip_suffix(BUILD_PLACE) {
            for line in script.lines() {
                add_line(&mut text, &[indent, line]);
            }
        } else {
            add_line(&mut text, &[line]);
        }
    }
    text
}

fn add_line(text: &mut String, parts: &[&str]) {
    for part in parts {
        text.push_str(part);
    }
    text.push('\n');
}

#[cfg(test)]
mod tests {
    use std::io;

    use kinhin_testkit::os::Call;
    use regex::Regex;

    use super::super::projects::tests::Rig;
    use super::*;
    use crate::workflow::yaml::parse;

    fn written(system: CiSystem) -> String {
        let labels = labels(usual_labels(system)).unwrap();
        template(system, &labels, "ghcr.io/x/y:1")
    }

    /// `VideoTests.testEveryCISystemGetsAVideoPipeline`
    #[test]
    fn each_system_gets_a_file_that_it_can_read() {
        let rig = Rig::new();
        let place = Regex::new("@[A-Z]+@").unwrap();
        for (system, runner) in [
            (CiSystem::Github, "runs-on: [self-hosted, linux]"),
            (CiSystem::Gitea, "runs-on: [linux]"),
            (CiSystem::Forgejo, "runs-on: [linux]"),
            (CiSystem::Gitlab, "tags: [linux]"),
            (CiSystem::Bitbucket, "runs-on: [self.hosted, linux.shell]"),
            (CiSystem::Azure, "demands: [linux]"),
            (CiSystem::Buildkite, "agents: { queue: \"kinhin\" }"),
        ] {
            let name = system.name();
            let files = write_pipeline(&rig.repository, system, None, "ghcr.io/x/y:1").unwrap();
            assert_eq!(files.files[0], rig.repository.at(path(system)));
            assert!(!files.notes.is_empty(), "{name}");
            let text = rig.text(path(system));
            assert!(parse(&text).unwrap().unwrap().is_mapping(), "{name}");
            for part in [runner, "ghcr.io/x/y:1", ".kinhin/videos/out", "docker run --rm"] {
                assert!(text.contains(part), "{name}: {part}");
            }
            assert!(!place.is_match(&text) && !text.contains("\n\n\n"), "{text}");
            let again = write_pipeline(&rig.repository, system, None, "i");
            let existing = files.files[0].display().to_string();
            assert_eq!(again, Err(VideoError::AlreadyExists(existing)));
        }
    }

    #[test]
    fn gitlab_is_told_to_run_the_file() {
        let include = "include:\n  - local: .gitlab/kinhin-video.yml\n";
        for (main, files, notes) in [(None, 2, 1), (Some("stages: []\n"), 1, 2), (Some(include), 1, 1)] {
            let rig = Rig::new();
            if let Some(text) = main {
                rig.write(".gitlab-ci.yml", text);
            }
            let written = write_pipeline(&rig.repository, CiSystem::Gitlab, None, "i").unwrap();
            assert_eq!((written.files.len(), written.notes.len()), (files, notes));
            assert_eq!(
                rig.text(".gitlab-ci.yml").ends_with(include),
                main != Some("stages: []\n")
            );
        }
        let rig = Rig::new();
        rig.os.fail(Call::Open, 2, io::ErrorKind::PermissionDenied);
        assert!(write_pipeline(&rig.repository, CiSystem::Gitlab, None, "i").is_err());
    }

    /// `VideoTests.testTheWorkflowTemplateIsPinnedLeastPrivilegeAndKeepsInputsOutOfTheScript` and
    /// `testForgeHostedWorkflowsUseFullURLActionsPinnedToCommits`
    #[test]
    fn actions_are_pinned_and_inputs_stay_out_of_the_script() {
        for (system, uses) in [
            (CiSystem::Github, "uses: actions/[a-z-]+@[0-9a-f]{40} # v"),
            (
                CiSystem::Gitea,
                "uses: https://github.com/actions/[a-z-]+@[0-9a-f]{40} # v",
            ),
        ] {
            let text = written(system);
            assert!(text.contains("permissions:\n  contents: read\n") && !text.contains("secrets."));
            let uses = Regex::new(uses).unwrap();
            assert_eq!(uses.find_iter(&text).count(), 2);
            assert_eq!(text.matches("uses:").count(), 2);
            assert_eq!(text.matches("${{").count(), text.matches(": ${{ inputs.").count());
        }
    }

    #[test]
    fn labels_are_words() {
        assert_eq!(labels("self-hosted, linux"), Some(vec!["self-hosted", "linux"]));
        for list in ["", "ok,,x", "a]\n  evil: [b", "-a"] {
            assert_eq!(labels(list), None);
        }
        let rig = Rig::new();
        let write = |runs_on: &str, image: &str| {
            let written = write_pipeline(&rig.repository, CiSystem::Azure, Some(runs_on), image);
            written.map(|_| rig.text(path(CiSystem::Azure)))
        };
        assert_eq!(
            write("a b", "i"),
            Err(VideoError::InvalidName("--runs-on a b".to_owned()))
        );
        assert!(write("a", "x\"\nevil: y").is_err());
        assert!(write("big-one,b", "i").unwrap().contains("demands: [big_one, b]"));
        assert_eq!(tags(&["a", "b=c=d"]), "a: \"true\", b: \"c=d\"");
    }

    /// `VideoTests.testOnFleetExplainsHowToRunOtherSystemsByHand`
    #[test]
    fn the_other_systems_are_started_by_hand() {
        for system in CiSystem::ALL {
            let hint = manual_run_hint(system);
            assert!(
                hint.contains(&format!("--ci {}`, start it from ", system.name())),
                "{hint}"
            );
        }
    }

    /// `VideoTests.testTheBuildShellPassesOnlyTheGivenOptions`
    #[cfg(unix)]
    #[test]
    fn the_script_passes_on_what_is_set_and_each_value_as_one_word() {
        use std::fs;
        use std::os::unix::fs::PermissionsExt;
        use std::process::Command;

        let rig = Rig::new();
        let docker = rig.write(
            "bin/docker",
            "#!/bin/sh\nfor a in \"$@\"; do printf '%s\\n' \"$a\"; done > args\n",
        );
        fs::set_permissions(&docker, fs::Permissions::from_mode(0o755)).unwrap();
        let ran = Command::new("/bin/sh")
            .args(["-c", BUILD])
            .current_dir(rig.repository.folder())
            .env_clear()
            .env("PATH", format!("{}:/usr/bin:/bin", docker.parent().unwrap().display()))
            .envs([
                ("VIDEO_IMAGE", "img:1"),
                ("VIDEO_PROJECT", "launch"),
                ("VIDEO_THEME", "midnight"),
                ("VIDEO_MUSIC", "a track; rm -rf /"),
                ("VIDEO_FPS", "60"),
                ("VIDEO_FAST", "true"),
            ])
            .status();
        assert!(ran.unwrap().success());
        let text = rig.text("args");
        let (_, words) = text.split_once("img:1\n").unwrap();
        assert_eq!(
            words.lines().collect::<Vec<_>>(),
            [
                "/work/scripts/container-build.sh",
                "--project",
                "launch",
                "--theme",
                "midnight",
                "--music",
                "a track; rm -rf /",
                "--fps",
                "60",
                "--fast"
            ]
        );
    }
}
