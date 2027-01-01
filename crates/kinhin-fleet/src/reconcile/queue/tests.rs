//! `QueueFifoTests` and `QueueRepeatTests`.

use kinhin_domain::JobCorrelation;

use super::*;

/// `name@repository#id+seconds`; every part but the name is optional.
fn job(text: &str) -> ForgeJob {
    let (text, seconds) = text.split_once('+').map_or((text, None), |(text, at)| (text, Some(at)));
    let (text, id) = text.split_once('#').map_or((text, None), |(text, id)| (text, Some(id)));
    let (name, repository) = text.split_once('@').map_or((text, None), |(name, of)| (name, Some(of)));
    let date = |seconds: &str| Timestamp::from_unix_seconds(1_797_000_000.0 + seconds.parse::<f64>().unwrap()).unwrap();
    ForgeJob {
        repository: repository.map(str::to_owned),
        correlation: Some(JobCorrelation {
            job_id: id.map(str::to_owned),
            enqueued_at: seconds.map(date),
            ..JobCorrelation::default()
        }),
        ..ForgeJob::new(name)
    }
}

fn answer(account: &str, attributes_by_repo: bool, jobs: &str) -> Answer {
    Answer {
        account: account.to_owned(),
        server: "https://git.example.com".to_owned(),
        is_refused: false,
        attributes_by_repo,
        jobs: jobs.split_whitespace().map(job).collect(),
    }
}

fn names(answers: &[Answer]) -> Vec<(&str, Vec<&str>)> {
    answers
        .iter()
        .map(|answer| {
            let jobs = answer.jobs.iter().map(|job| job.name.as_str()).collect();
            (answer.account.as_str(), jobs)
        })
        .collect()
}

/// `testTheNarrowerAccountClaimsFirstAndARefusedOneLast`
#[test]
fn a_job_two_accounts_see_counts_once() {
    let org = answer(
        "a-org",
        true,
        "both@acme/api#1 mine@acme/web#2 anon@acme/api anon@acme/api",
    );
    let repo = answer("b-repo", false, "both@acme/api#1 other@acme/api#3 anon@acme/api");
    let merged = merge(vec![org.clone(), repo.clone()]);
    let expected = [
        ("a-org", vec!["mine", "anon", "anon"]),
        ("b-repo", vec!["both", "other", "anon"]),
    ];
    assert_eq!(names(&merged), expected);

    // Not for an account that gets no runner.
    let refused = Answer {
        is_refused: true,
        ..repo
    };
    let merged = merge(vec![org, refused]);
    assert_eq!(names(&merged)[0].1, ["both", "mine", "anon", "anon"]);

    // Nor when it is not known whether it is the same job.
    let uncorrelated = Answer {
        jobs: vec![ForgeJob::new("bare"), job("nowhere#1")],
        ..answer("a", false, "")
    };
    let other = Answer {
        account: "b".to_owned(),
        ..uncorrelated.clone()
    };
    let merged = merge(vec![uncorrelated, other]);
    assert!(merged.iter().all(|answer| answer.jobs.len() == 2));

    // The same id in another repository is another job, and equal accounts go by name.
    let same = [
        answer("b", false, "x@acme/api#1"),
        answer("a", false, "x@acme/api#1 y@acme/web#1"),
    ];
    assert_eq!(names(&merge(same.to_vec())), [("a", vec!["x", "y"]), ("b", vec![])]);

    // So is that of another server. Swift drops it there, and it never gets a runner.
    let mirror = Answer {
        server: "https://mirror.example.com".to_owned(),
        ..answer("c", false, "x@acme/api#1")
    };
    let merged = merge(vec![same[1].clone(), mirror]);
    assert_eq!(names(&merged), [("a", vec!["x", "y"]), ("c", vec!["x"])]);
}

fn on(runtime: RuntimeId) -> Place {
    Place {
        runtime,
        image: None,
        unservable: None,
        size: None,
    }
}

/// One workflow that was started twice, on a forge that gives its jobs ids and on one that does not.
#[test]
fn no_two_jobs_share_an_id() {
    let ids = |jobs: &str| {
        let listed = waiting(&[answer("a", true, jobs)], |_, _| on(RuntimeId::Docker));
        listed.into_iter().map(|job| job.id).collect::<Vec<_>>()
    };
    assert_eq!(ids("x@r/one#1 x@r/one#2"), ["a#1", "a#2"]);
    let first = ids("x@r/one x@r/one y@r/one x@r/one x@r/two");
    assert_eq!(
        first,
        ["a/r/one/x", "a/r/one/x~2", "a/r/one/y", "a/r/one/x~3", "a/r/two/x"]
    );
    assert_eq!(ids("x@r/one x@r/one y@r/one x@r/one x@r/two"), first);
}

#[test]
fn the_oldest_job_is_first_and_one_without_a_date_last() {
    let answers = merge(vec![
        answer("a", true, "undated@r/one new@r/one#7+30 old@r/two+10"),
        answer("b", false, "middle@r/three+20"),
    ]);
    let listed = waiting(&answers, |_, job| {
        let is_new = job.name == "new";
        on(if is_new { RuntimeId::Host } else { RuntimeId::Docker })
    });
    let shown: Vec<_> = listed.iter().map(|job| (job.position, job.id.as_str())).collect();
    let expected = [
        (1, "a/r/two/old"),
        (2, "b/r/three/middle"),
        (3, "a#7"),
        (4, "a/r/one/undated"),
    ];
    assert_eq!(shown, expected);
    assert_eq!(listed[2].name, "new");
    assert_eq!(
        listed.iter().map(|job| job.pool).collect::<Vec<_>>(),
        [RuntimeId::Docker, RuntimeId::Docker, RuntimeId::Host, RuntimeId::Docker]
    );
    assert_eq!(listed[2].repo.as_deref(), Some("r/one"));
    assert_eq!(listed[2].account, "a");
    assert_eq!(listed[2].enqueued_at, enqueued_at(&job("x+30")));
    assert_eq!(listed[3].enqueued_at, None);
}

/// The part of `QueueSnapshotTests` about jobs that a scale set handed out.
#[test]
fn a_job_that_was_given_to_an_account_no_longer_waits() {
    let given = |text| ForgeJob {
        is_assigned: true,
        ..job(text)
    };
    let mut hub = answer("a", true, "new@r/one#1+30 old@r/one#2+10");
    hub.jobs.extend([given("late@r/one#3+40"), given("undated@r/one#4")]);
    let same = Answer {
        jobs: vec![given("late@r/one#3+40"), job("old@r/one#2+10")],
        ..answer("b", true, "")
    };
    let answers = merge(vec![hub, same]);
    assert_eq!(
        names(&answers),
        [("a", vec!["undated", "late", "old", "new"]), ("b", vec!["late"])]
    );
    let shown = waiting(&answers, |_, _| on(RuntimeId::Docker));
    let shown: Vec<_> = shown.iter().map(|job| job.name.as_str()).collect();
    assert_eq!(shown, ["old", "new"]);
    assert_eq!(by_repo(&answers), Some(BTreeMap::from([("r/one".to_owned(), 2)])));
    assert_eq!(planned_date(&given("undated")), Timestamp::from_unix_seconds(0.0).ok());
    assert_eq!(planned_date(&job("undated")), None);
}

#[test]
fn a_job_without_an_id_is_named_by_what_it_asks_for() {
    let labeled = ForgeJob {
        labels: Some(vec!["x64".to_owned(), "docker".to_owned()]),
        ..ForgeJob::new("build")
    };
    assert_eq!(queue_key("main", &labeled), "main/-/build[docker,x64]");
}

#[test]
fn jobs_are_counted_by_repository_only_for_accounts_with_several() {
    let org = answer("a", true, "x@r/one y@r/one z@r/two w");
    let repo = answer("b", false, "x@r/three");
    assert_eq!(by_repo(std::slice::from_ref(&repo)), None);
    let expected = BTreeMap::from([("r/one".to_owned(), 2), ("r/two".to_owned(), 1)]);
    assert_eq!(by_repo(&[org, repo]), Some(expected));
}
