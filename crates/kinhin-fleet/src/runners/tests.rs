//! `RunnerDirectoryTests`.

use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::{FakeForge, ForgeOperation};

use super::*;

const TTL: Duration = Duration::from_secs(5);

fn names(runners: &Result<Vec<ForgeRunner>, Unread>) -> Vec<&str> {
    let runners = runners.as_ref().unwrap();
    runners.iter().map(|runner| runner.name.as_str()).collect()
}

fn calls(forge: &FakeForge) -> usize {
    forge.control().count(ForgeOperation::Runners)
}

/// `testReadsWithinTheTTLShareOneCall`, `testAnExpiredEntryIsRefetched`, `testAFailedReadIsNotCached`
#[tokio::test(start_paused = true)]
async fn one_list_serves_everyone_for_a_while() {
    let forge = FakeForge::gitea();
    let directory = Directory::new(TTL);
    forge.register("a", false);
    assert_eq!(names(&directory.recent(&forge).await), ["a"]);
    forge.register("b", false);
    tokio::time::advance(TTL.saturating_sub(Duration::from_millis(1))).await;
    assert_eq!(names(&directory.recent(&forge).await), ["a"]);
    assert_eq!(calls(&forge), 1);

    // A fresh list is for everyone too.
    assert_eq!(names(&directory.fresh(&forge).await), ["a", "b"]);
    assert_eq!(names(&directory.recent(&forge).await), ["a", "b"]);
    assert_eq!(calls(&forge), 2);
    tokio::time::advance(TTL).await;
    directory.recent(&forge).await.unwrap();
    assert_eq!(calls(&forge), 3);
}

/// `testManyWatchersCostFewRunnerListCalls`
#[tokio::test(start_paused = true)]
async fn all_who_wait_get_the_answer_of_one_call() {
    let forge = Arc::new(FakeForge::gitea());
    let directory = Arc::new(Directory::new(TTL));
    for fails in [false, true] {
        tokio::time::advance(TTL).await;
        let before = calls(&forge);
        if fails {
            forge
                .control()
                .fail_next(ForgeOperation::Runners, || FakeError::new("down").into());
        }
        let mut call = forge.control().park_next(ForgeOperation::Runners);
        let reads: Vec<_> = (0..3)
            .map(|_| {
                let (forge, directory) = (Arc::clone(&forge), Arc::clone(&directory));
                tokio::spawn(async move { directory.recent(&*forge).await })
            })
            .collect();
        call.reached().await;
        // The answer comes later than the others began to wait.
        tokio::time::advance(Duration::from_millis(1)).await;
        call.release();
        for read in reads {
            let answer = read.await.unwrap();
            assert_eq!(answer.is_err(), fails);
            if let Err(error) = answer {
                assert_eq!(error.to_string(), "down");
            }
        }
        assert_eq!(calls(&forge), before + 1);
    }
    // Who comes after the failure asks again.
    assert_eq!(names(&directory.recent(&*forge).await), [""; 0]);
}

/// `testCachedReadIsStaleByDesignAndFreshReadIsNot`
#[tokio::test(start_paused = true)]
async fn a_fresh_read_is_newer_than_a_call_that_is_under_way() {
    let forge = Arc::new(FakeForge::gitea());
    let directory = Arc::new(Directory::new(TTL));
    let slot = directory.slot(&*forge);
    let asked = Instant::now();
    tokio::time::advance(Duration::from_secs(1)).await;
    forge.register("new", false);
    assert_eq!(names(&directory.fresh(&*forge).await), ["new"]);
    // The older call ends only now.
    slot.keep(asked, Ok(Vec::new()));
    assert_eq!(names(&directory.recent(&*forge).await), ["new"]);
    assert_eq!(calls(&forge), 1);

    forge
        .control()
        .fail_next(ForgeOperation::Runners, || FakeError::new("down").into());
    assert!(directory.fresh(&*forge).await.is_err());
    assert_eq!(
        names(&directory.recent(&*forge).await),
        ["new"],
        "a failure says nothing about the list"
    );
}
