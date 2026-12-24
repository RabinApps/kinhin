//! `container stats`. `ContainerStatsTests` and `UsageSamplerTests`.

use std::time::Duration;

use kinhin_domain::{ResourceUsage, Runtime, RuntimeError};
use serde_json::json;
use tokio::time::advance;
use tokio_util::sync::CancellationToken;

use super::Mac;
use crate::fake::{Answer, failure, ok};
use crate::id;

// testParsesAppleStatsMemoryOnly, testParsesAppleCPUCounters, testAppleStatsWithCountersPairsUsageAndCounter
#[tokio::test(start_paused = true)]
async fn the_cpu_is_what_was_used_since_the_last_look() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let look = async |microseconds: u64| {
        let entries = json!([
            {"id": "kinhin-2", "cpuUsageUsec": microseconds, "memoryUsageBytes": 1_073_741_824,
             "memoryLimitBytes": 4_294_967_296_i64},
            {"id": "kinhin-bare"},
            {"id": "buildkit", "cpuUsageUsec": 7},
        ]);
        mac.tool().next("stats", [Answer::Result(ok(&entries.to_string()))]);
        let found = runtime.usage(&CancellationToken::new()).await.unwrap();
        assert_eq!(found.len(), 2);
        assert_eq!(found[&id("kinhin-bare")], ResourceUsage::default());
        let usage = found[&id("kinhin-2")];
        assert_eq!((usage.memory_used_mb, usage.memory_limit_mb), (Some(1024), Some(4096)));
        usage.cpu_percent
    };
    assert_eq!(look(5_000_000).await, None, "only a counter so far");
    advance(Duration::from_secs(2)).await;
    assert_eq!(look(8_000_000).await, Some(150.0));
    assert_eq!(look(9_000_000).await, None, "no time went by");
    advance(Duration::from_secs(1)).await;
    assert_eq!(look(1_000).await, None, "the container was restarted");
    assert_eq!(mac.lines()[0], "stats --no-stream --format json");
}

#[tokio::test]
async fn stats_that_cannot_be_read_are_an_error() {
    let mut mac = Mac::new();
    let cancel = CancellationToken::new();
    let answers = [
        Answer::Result(failure("down")),
        Answer::Result(ok("no")),
        Answer::Missing,
    ];
    mac.tool().next("stats", answers);
    let runtime = mac.runtime();
    let error = runtime.usage(&cancel).await.unwrap_err();
    assert_eq!(error.to_string(), "container: reading container stats failed: down");
    let error = runtime.usage(&cancel).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "container: reading container stats failed: unexpected output shape"
    );
    assert!(runtime.usage(&cancel).await.is_err());
    cancel.cancel();
    mac.tool().next("stats", [Answer::Hangs]);
    assert!(matches!(runtime.usage(&cancel).await, Err(RuntimeError::Cancelled)));
    mac.settings.binary = Some(mac.bench.disk.path().join("gone"));
    assert!(mac.runtime().usage(&CancellationToken::new()).await.is_err());
}
