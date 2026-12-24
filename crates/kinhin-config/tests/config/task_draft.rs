//! A task that someone typed, and how it gets into the file. `TasksConfigEditorTests` and `TaskDraftTests`.

use std::collections::BTreeMap;

use kinhin_config::{
    CronExpression, Edit, Facts, MissedRuns, SandboxProfile, ScheduleDraft, Task, TaskConcurrency, TaskDraft,
    TaskIsolation, TaskRuntime, TaskSchedule, TaskSecret, duration_seconds, edit, token_name,
};
use kinhin_domain::{HostOs, InstanceNaming};

use crate::support::{Disk, config, host};

fn read(draft: &TaskDraft) -> Result<Task, String> {
    let facts = Facts {
        host: host(HostOs::Linux),
        naming: &InstanceNaming::default(),
        home: "/home/me",
        support_directory: "/home/me/.local/share/kinhin",
        time_zone: "Europe/London",
        probe: &Disk::default(),
    };
    draft.read(&facts).map_err(|error| error.to_string())
}

fn draft(name: &str) -> TaskDraft {
    TaskDraft {
        name: name.to_owned(),
        run: "make".to_owned(),
        ..TaskDraft::default()
    }
}

fn texts(texts: &[&str]) -> Vec<String> {
    texts.iter().map(|text| (*text).to_owned()).collect()
}

fn secret(item: &str, in_environment: bool) -> TaskSecret {
    TaskSecret {
        keychain: item.to_owned(),
        in_environment,
    }
}

/// A task with something else than the default in most keys.
fn full() -> TaskDraft {
    TaskDraft {
        run: "set -e\necho \"a: b\" # c".to_owned(),
        schedule: Some(ScheduleDraft {
            cron: Some("0 3 * * *".to_owned()),
            time_zone: Some("Europe/London".to_owned()),
            every: None,
        }),
        runtime: Some("docker".to_owned()),
        image: Some("tools:1".to_owned()),
        timeout: Some(5400),
        retries: Some(2),
        concurrency: Some("queue".to_owned()),
        missed: Some("run-once".to_owned()),
        env: BTreeMap::from([("LEVEL".to_owned(), "~".to_owned())]),
        secrets: BTreeMap::from([
            ("KEY".to_owned(), secret("api", false)),
            ("PASS".to_owned(), secret("pass", true)),
        ]),
        artifacts: texts(&["out/*.txt"]),
        notify: Some(false),
        ..draft("nightly")
    }
}

/// What a task in the sandbox can say besides.
fn sandboxed() -> TaskDraft {
    TaskDraft {
        schedule: Some(ScheduleDraft {
            every: Some(21_600),
            ..ScheduleDraft::default()
        }),
        isolation: Some("shared".to_owned()),
        profile: Some("node".to_owned()),
        timeout: Some(90),
        network: texts(&["example.com"]),
        allow_read: texts(&["/data"]),
        inspect_tls: true,
        ..draft("web")
    }
}

fn save(text: &str, old: Option<&Task>, new: &Task) -> Result<String, String> {
    let (old, new) = (old.cloned().map(Box::new), Box::new(new.clone()));
    edit(text, &[Edit::SaveTask { old, new }]).map_err(|error| error.to_string())
}

#[test]
fn a_draft_is_read_like_an_entry_of_the_file() {
    let task = read(&full()).unwrap();
    assert_eq!(
        (
            task.isolation,
            task.runtime,
            task.timeout,
            task.concurrency,
            task.missed
        ),
        (
            TaskIsolation::Strict,
            Some(TaskRuntime::Docker),
            5400,
            TaskConcurrency::Queue,
            MissedRuns::RunOnce
        )
    );
    assert_eq!(read(&sandboxed()).unwrap().profile, SandboxProfile::Node);
    let every = |every| TaskDraft {
        schedule: Some(ScheduleDraft {
            every: Some(every),
            ..ScheduleDraft::default()
        }),
        ..draft("a")
    };
    for (draft, expected) in [
        (draft(""), "task.name must be letters"),
        (every(5), "task.schedule.every must be at least 1m, got '5s'"),
        (every(-60), "task.schedule.every: invalid duration '-60s'"),
        (
            TaskDraft {
                isolation: Some("none".to_owned()),
                ..full()
            },
            "task: isolation none runs on this",
        ),
    ] {
        let why = read(&draft).unwrap_err();
        assert!(why.starts_with(&format!("config: {expected}")), "{why}");
    }
}

/// `TasksConfigEditorTests.testAddCreatesSection` and the ones beside it.
#[test]
fn a_new_task_is_written_with_what_is_not_the_default() {
    let small = read(&draft("small")).unwrap();
    let text = save("max_runners: 2 # ours\n", None, &small).unwrap();
    assert_eq!(
        text,
        "max_runners: 2 # ours\ntasks:\n  - name: \"small\"\n    run: \"make\"\n"
    );
    let mut all = vec![small];
    let mut text = text;
    for draft in [full(), sandboxed()] {
        let task = read(&draft).unwrap();
        text = save(&text, None, &task).unwrap();
        all.push(task);
        assert_eq!(config(&text).tasks, all, "{text}");
    }
    for part in ["timeout: 90m\n", "every: 6h\n", "timeout: 90s\n", "isolation: shared\n"] {
        assert!(text.contains(part), "{part} {text}");
    }
    let why = save(&text, None, &read(&draft("web")).unwrap()).unwrap_err();
    assert_eq!(why, "a task named 'web' already exists");
}

#[test]
fn a_change_leaves_the_rest_of_the_entry_alone() {
    let text = "tasks:\n  # every night\n  - name: nightly # ours\n    run: |\n      make\n      make test\n    \
                isolation: strict # as before\n    env:\n      A: \"1\" # one\n      B: \"2\"\n    timeout: 90m\n  \
                - {name: other, run: x}\n";
    let old = &config(text).tasks[0];
    assert_eq!(save(text, Some(old), old).unwrap(), text);

    let mut new = old.clone();
    new.name = "weekly".to_owned();
    new.retries = 1;
    new.timeout = 3600;
    new.env.insert("B".to_owned(), "3".to_owned());
    let changed = save(text, Some(old), &new).unwrap();
    assert_eq!(config(&changed).tasks[0], new);
    for part in [
        "# every night\n  - name: \"weekly\" # ours\n    run: |\n      make\n",
        "isolation: strict # as before",
        "A: \"1\" # one\n      B: \"3\"\n",
        "  - {name: other, run: x}\n",
    ] {
        assert!(changed.contains(part), "{part} {changed}");
    }
    assert!(!changed.contains("timeout"), "{changed}");

    // Every key can come and go.
    for draft in [full(), sandboxed()] {
        let mut full = read(&draft).unwrap();
        full.name.clone_from(&old.name);
        let there = save(text, Some(old), &full).unwrap();
        assert_eq!(config(&there).tasks[0], full, "{there}");
        let back = save(&there, Some(&full), old).unwrap();
        assert_eq!(&config(&back).tasks[0], old, "{back}");
    }
}

#[test]
fn a_task_that_is_not_there_or_twice_is_not_saved() {
    let text = "tasks: [{name: a, run: x}, {name: b, run: y}]\n";
    let tasks = config(text).tasks;
    assert_eq!(
        save(text, Some(&tasks[0]), &tasks[1]),
        Err("a task named 'b' already exists".to_owned())
    );
    assert_eq!(
        save("tasks: []\n", Some(&tasks[0]), &tasks[0]),
        Err("no task named 'a' in config.yaml".to_owned())
    );
    assert_eq!(
        save("max_runners: 2\n", Some(&tasks[0]), &tasks[0]),
        Err("no task named 'a' in config.yaml".to_owned())
    );
}

/// Written down, it would no longer be that of the machine.
#[test]
fn a_time_zone_that_nobody_wrote_is_not_written() {
    let text = "tasks:\n  - {name: a, run: x, schedule: {cron: \"0 3 * * *\"}}\n";
    let old = &config(text).tasks[0];
    let mut new = old.clone();
    let cron = CronExpression::parse("0 4 * * *").unwrap();
    new.schedule = Some(TaskSchedule::Cron {
        expression: cron,
        time_zone: "Europe/London".to_owned(),
        is_zone_written: false,
    });
    let changed = save(text, Some(old), &new).unwrap();
    assert!(
        changed.contains("0 4 * * *") && !changed.contains("timezone"),
        "{changed}"
    );
}

#[test]
fn a_length_of_time_and_the_name_of_a_token_are_read_for_a_command() {
    assert_eq!(
        ["90s", "6h", "soon"].map(duration_seconds),
        [Some(90), Some(21_600), None]
    );
    assert_eq!(["ops", "a b"].map(token_name), [Some("ops".to_owned()), None]);
}
