use std::{fs, io};

use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;

use super::*;

const WORKFLOW: &str = "name: CI # the name
on: [push]
jobs:
  build:
    runs-on: ubuntu-latest # GitHub's
    steps:
      - run: echo hi
  test:
    name: All tests
    runs-on:
      - self-hosted
      # not here
      - macos
    steps:
      - run: echo test
  any:
    runs-on: ${{ matrix.os }}
";

/// What the jobs get here.
fn mine(labels: &[String]) -> Vec<String> {
    let kept = labels.iter().filter(|label| *label == "self-hosted");
    kept.cloned().chain(["mine".to_owned()]).collect()
}

struct Rig {
    disk: TempDir,
    os: FaultyOs,
}

impl Rig {
    fn new() -> Self {
        let rig = Self {
            disk: TempDir::new().unwrap(),
            os: FaultyOs::new(),
        };
        fs::create_dir_all(rig.at("repo/.git")).unwrap();
        rig
    }

    fn at(&self, path: &str) -> PathBuf {
        path.split('/')
            .fold(real(self.disk.path()), |folder, name| folder.join(name))
    }

    fn write(&self, name: &str, text: &str) -> PathBuf {
        let path = self.at("repo/.github/workflows").join(name);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(&path, text).unwrap();
        path
    }

    fn open(&self, text: &str) -> RoutableWorkflow {
        RoutableWorkflow::open(&self.os, &self.write("ci.yml", text)).unwrap()
    }
}

fn plan(workflow: &RoutableWorkflow, job: Option<&str>) -> Result<RoutePlan, RouteError> {
    workflow.plan(&workflow.jobs(job)?, mine)
}

/// `testReplacesScalarRunsOnPreservingComments` and `testBlockStyleListCollapsesToFlow`
#[test]
fn every_job_with_labels_is_edited_and_the_rest_stays() {
    for text in [WORKFLOW.to_owned(), WORKFLOW.replace('\n', "\r\n")] {
        let rig = Rig::new();
        let workflow = rig.open(&text);
        let plan = plan(&workflow, None).unwrap();
        let ids: Vec<_> = plan.edits.iter().map(|edit| edit.id.as_str()).collect();
        assert_eq!((ids, plan.edits[1].after.len()), (vec!["build", "test"], 2));
        let reason = "cannot edit job 'any': its runs-on: is '${{ matrix.os }}'; route it with `kinhin runtimes route \
                      add` or edit the workflow by hand";
        assert_eq!(plan.skipped[0].reason(), reason);
        let end = if text.contains('\r') { "\r\n" } else { "\n" };
        let list = ["runs-on:", "- self-hosted", "# not here", "- macos"].join(&format!("{end}      "));
        let expected = text
            .replace("runs-on: ubuntu-latest", "runs-on: [mine]")
            .replace(&list, "runs-on: [self-hosted, mine]");
        assert_eq!(plan.text, expected);
        // Nothing is written until somebody says so.
        assert_eq!(fs::read_to_string(&workflow.document.path).unwrap(), text);
        workflow.write(&rig.os, &plan).unwrap();
        assert_eq!(fs::read_to_string(&workflow.document.path).unwrap(), expected);
        assert_eq!(fs::read_dir(rig.at("repo/.github/workflows")).unwrap().count(), 1);
    }
}

#[test]
fn one_job_is_found_by_its_id_or_its_name() {
    let rig = Rig::new();
    let workflow = rig.open(WORKFLOW);
    for name in ["TEST", "all Tests"] {
        let plan = plan(&workflow, Some(name)).unwrap();
        assert_eq!((plan.edits.len(), plan.edits[0].id.as_str()), (1, "test"));
        assert!(plan.text.contains("runs-on: ubuntu-latest # GitHub's\n"));
    }
    let unknown = plan(&workflow, Some("x")).unwrap_err();
    let text = "no job named 'x'; known jobs: build (build), test (All tests), any (any)";
    assert_eq!((unknown.to_string().as_str(), unknown.is_usage()), (text, true));
}

#[test]
fn a_job_that_is_right_stays_as_it_is_written() {
    let rig = Rig::new();
    let text = "jobs:\n  a:\n    runs-on: [ self-hosted,\n      mine ] # as I like it\n";
    let workflow = rig.open(text);
    let plan = plan(&workflow, None).unwrap();
    assert_eq!((plan.text.as_str(), plan.edits[0].is_change()), (text, false));
}

#[test]
fn a_job_without_plain_labels_is_skipped() {
    for (line, shown) in [
        ("uses: ./a.yml", "absent"),
        ("runs-on: {group: big, labels: [a]}", "big: [a]"),
        ("runs-on: ''", ""),
        ("runs-on: [a, '']", "[a, ]"),
        ("runs-on: &x a", "a"),
    ] {
        let rig = Rig::new();
        let workflow = rig.open(&format!("jobs: {{j: {{{line}}}}}\n"));
        let plan = plan(&workflow, None).unwrap();
        assert_eq!((plan.edits.len(), plan.skipped[0].runs_on.as_str()), (0, shown));
        assert_eq!(plan.text, workflow.text);
    }
}

#[test]
fn a_job_that_is_written_elsewhere_is_skipped() {
    let rig = Rig::new();
    let workflow = rig.open("jobs:\n  a: &a\n    runs-on: x\n  b: *a\n");
    let plan = plan(&workflow, Some("b")).unwrap();
    assert_eq!((plan.edits.len(), plan.skipped[0].runs_on.as_str()), (0, "x"));
}

#[test]
fn jobs_that_share_a_part_are_not_edited() {
    let rig = Rig::new();
    for text in [
        // `b` would change too, and the other one would lose what it refers to.
        "jobs:\n  a: &a\n    runs-on: x\n  b: *a\n",
        "jobs:\n  a:\n    runs-on: [&x x]\n    env: {A: *x}\n",
        // The rest of the line would be a comment.
        "jobs: {a: {runs-on: # why\n x, steps: []}}\n",
    ] {
        let refused = plan(&rig.open(text), Some("a")).unwrap_err();
        assert_eq!(
            (&refused, refused.is_usage()),
            (&RouteError::Entangled("ci.yml".to_owned()), true)
        );
    }
}

#[test]
fn a_workflow_is_found_by_its_name() {
    let rig = Rig::new();
    let repository = rig.at("repo");
    let find = |name| find_workflow(&rig.os, &repository, name).map_err(|error| error.to_string());
    let missing = format!(
        "no .github/workflows/ in {} — run from a repo checkout",
        repository.display()
    );
    assert_eq!(find("CI"), Err(missing));
    let first = rig.write("ci.yml", WORKFLOW);
    rig.write("broken.yml", "jobs: [");
    rig.write("notes.txt", WORKFLOW);
    let release = rig.write("Release.YAML", "jobs: {a: {}}");
    assert_eq!(find("ci"), Ok(first));
    assert_eq!(find("release"), Ok(release));
    let folder = rig.at("repo/.github/workflows");
    assert_eq!(find("x"), Err(format!("no workflow named 'x' in {}", folder.display())));
    rig.write("b.yml", WORKFLOW);
    let several = "more than one workflow named 'CI': b.yml, ci.yml — pass a file path instead";
    assert_eq!(find("CI"), Err(several.to_owned()));
}

#[test]
fn what_cannot_be_read_or_written_is_told() {
    let rig = Rig::new();
    let missing = rig.at("repo/no.yml");
    let refused = RoutableWorkflow::open(&rig.os, &missing).unwrap_err();
    assert_eq!(
        refused.to_string(),
        format!("no workflow file at {}", missing.display())
    );
    let file = rig.write("ci.yml", "x");
    let refused = RoutableWorkflow::open(&rig.os, &file).unwrap_err();
    assert_eq!(
        (refused.to_string().as_str(), refused.is_usage()),
        ("ci.yml defines no jobs", false)
    );
    fs::write(&file, "x".repeat(1024 * 1024 + 1)).unwrap();
    let refused = RoutableWorkflow::open(&rig.os, &file).unwrap_err().to_string();
    assert!(refused.starts_with("could not read ci.yml: "), "{refused}");

    // A link whose end nobody can see counts as one that leads outside.
    rig.os.fail(Call::Metadata, 2, io::ErrorKind::PermissionDenied);
    let refused = RoutableWorkflow::open(&rig.os, &file).unwrap_err();
    assert_eq!(
        (&refused, refused.is_usage()),
        (&RouteError::Outside(file.display().to_string()), true)
    );

    let workflow = rig.open(WORKFLOW);
    let plan = plan(&workflow, None).unwrap();
    rig.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    let refused = workflow.write(&rig.os, &plan).unwrap_err();
    assert!(
        refused
            .to_string()
            .starts_with(&format!("cannot write {}: ", file.display())),
        "{refused}"
    );
    fs::write(&file, "other").unwrap();
    let refused = workflow.write(&rig.os, &plan).unwrap_err();
    let text = "ci.yml was changed meanwhile, so nothing was written: run the command again";
    assert_eq!((refused.to_string().as_str(), refused.is_usage()), (text, false));
    assert_eq!(fs::read_to_string(&file).unwrap(), "other");
}

/// The file need not be in the repository that the command runs in.
#[test]
fn a_path_with_dots_is_worked_out_first() {
    let rig = Rig::new();
    fs::create_dir_all(rig.at("other")).unwrap();
    fs::write(rig.at("other/ci.yml"), WORKFLOW).unwrap();
    let path = rig.at("repo").join("..").join("other").join(".").join("ci.yml");
    let workflow = RoutableWorkflow::open(&rig.os, &path).unwrap();
    assert_eq!(workflow.document.path, rig.at("other/ci.yml"));
}

#[cfg(unix)]
#[test]
fn a_link_is_followed_only_within_the_repository() {
    use std::os::unix::fs::symlink;

    let rig = Rig::new();
    let file = rig.write("ci.yml", WORKFLOW);
    let link = rig.at("repo/link.yml");
    symlink(&file, &link).unwrap();
    let workflow = RoutableWorkflow::open(&rig.os, &link).unwrap();
    let plan = plan(&workflow, None).unwrap();
    workflow.write(&rig.os, &plan).unwrap();
    assert!(link.is_symlink());
    assert_eq!(fs::read_to_string(&file).unwrap(), plan.text);

    let theirs = rig.at("theirs.yml");
    fs::write(&theirs, WORKFLOW).unwrap();
    let out = rig.at("repo/.github/workflows/out.yml");
    symlink(&theirs, &out).unwrap();
    let refused = RoutableWorkflow::open(&rig.os, &out).unwrap_err();
    let text = format!(
        "cannot edit {}: a symbolic link there leads outside the repository",
        out.display()
    );
    assert_eq!(refused.to_string(), text);
    // Nor is it one of those with a name.
    assert_eq!(find_workflow(&rig.os, &rig.at("repo"), "CI"), Ok(file.clone()));
    // A file that became such a link after it was read.
    let workflow = RoutableWorkflow::open(&rig.os, &file).unwrap();
    fs::write(&theirs, &workflow.text).unwrap();
    fs::remove_file(&file).unwrap();
    symlink(&theirs, &file).unwrap();
    let refused = workflow.write(&rig.os, &plan).unwrap_err();
    assert_eq!(refused, RouteError::Changed("ci.yml".to_owned()));
}
