//! `TartCachePruneTests`

use kinhin_domain::{RuntimeError, Timestamp};
use tokio_util::sync::CancellationToken;

use super::Mac;
use crate::fake::{Answer, failure, ok};

const NOW: f64 = 1_800_000_000.0;

async fn prune(mac: &Mac, max_gb: u32, max_age_days: u32) -> Result<Option<String>, RuntimeError> {
    let now = Timestamp::from_unix_seconds(NOW).unwrap();
    let cancel = CancellationToken::new();
    mac.runtime().prune_cache(max_gb, max_age_days, now, &cancel).await
}

#[tokio::test]
async fn only_the_bounds_that_are_set_are_given_to_tart() {
    for (max_gb, days, command, said) in [
        (50, 0, "--space-budget 50", "budget 50 GB"),
        (0, 7, "--older-than 7", "unused for 7 days"),
        (
            50,
            7,
            "--space-budget 50 --older-than 7",
            "budget 50 GB, unused for 7 days",
        ),
    ] {
        let mac = Mac::new();
        let done = prune(&mac, max_gb, days).await.unwrap();
        assert_eq!(done, Some(format!("pruned Tart's OCI cache ({said})")));
        assert_eq!(mac.lines(), [format!("prune --entries caches {command}")]);
    }
    let mac = Mac::new();
    assert_eq!(prune(&mac, 0, 0).await.unwrap(), None);
    assert!(mac.tool().calls().is_empty());
}

#[tokio::test]
async fn a_pull_keeps_the_cache_as_it_is() {
    let mut broken = failure("");
    broken.exit_code = 2;
    for found in [Answer::Result(ok("123\n")), Answer::Result(broken), Answer::Missing] {
        let mac = Mac::new();
        mac.tool().next("-f", [found]);
        let error = prune(&mac, 1, 0).await.unwrap_err();
        assert_eq!(error.to_string(), "skipped: a tart pull or clone is in progress");
        assert_eq!(mac.lines(), [""; 0]);
    }
}

#[tokio::test]
async fn a_pull_that_just_ended_does_too() {
    for (marker, waits) in [
        ((NOW - 150.5).to_string(), Some(2)),
        ((NOW + 90.0).to_string(), Some(0)),
        ((NOW - 3600.0).to_string(), None),
        ((NOW + 7200.0).to_string(), None),
        ("nonsense".to_owned(), None),
        ("nan".to_owned(), None),
    ] {
        let mac = Mac::new();
        std::fs::create_dir_all(&mac.settings.state).unwrap();
        std::fs::write(mac.state("tart-last-pull"), &marker).unwrap();
        let error = prune(&mac, 1, 0).await.err().map(|error| error.to_string());
        let expected = waits.map(|minutes| format!("skipped: a tart pull finished {minutes} min ago"));
        assert_eq!(error, expected, "{marker}");
    }
}

#[tokio::test]
async fn what_fails_is_an_error() {
    let mut mac = Mac::new();
    mac.tool()
        .next("prune", [Answer::Result(failure("Error: no")), Answer::Missing]);
    let error = prune(&mac, 1, 0).await.unwrap_err();
    assert_eq!(error.to_string(), "tart prune caches failed: Error: no");
    assert!(prune(&mac, 1, 0).await.is_err());
    mac.tool().next("-f", [Answer::Hangs]);
    let cancel = CancellationToken::new();
    cancel.cancel();
    let now = Timestamp::from_unix_seconds(NOW).unwrap();
    let cancelled = mac.runtime().prune_cache(1, 0, now, &cancel).await;
    assert!(matches!(cancelled, Err(RuntimeError::Cancelled)), "{cancelled:?}");
    mac.settings.binary = Some(mac.bench.disk.path().join("nothing-here"));
    assert!(prune(&mac, 1, 0).await.is_err());
}
