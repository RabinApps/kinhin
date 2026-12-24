//! `docker stats`. `ContainerStatsTests`.

use std::collections::BTreeMap;

use kinhin_domain::{HostOs, ResourceUsage, Runtime, RuntimeError};
use tokio_util::sync::CancellationToken;

use crate::fake::{Answer, failure, ok};
use crate::{Bench, id};

// testParsesDockerStats, testMalformedStatsReadAsEmpty, testStatsRunsDockerStats
#[tokio::test]
async fn each_container_of_the_fleet_is_measured() {
    let bench = Bench::new(HostOs::Linux);
    let lines = [
        r#"{"Name":"kinhin-a","CPUPerc":"12.50%","MemUsage":"512MiB / 2GiB","PIDs":"3"}"#,
        "WARNING: not json",
        r#"{"Name":"db","CPUPerc":"0.00%","MemUsage":"1.5GiB / 8GiB"}"#,
        r#"{"Name":"kinhin-ending","CPUPerc":"--","MemUsage":"-- / --"}"#,
        r#"{"Name":"kinhin-odd","MemUsage":"3MiB"}"#,
        r#"{"Name":"kinhin-bare"}"#,
    ];
    bench.docker.always("stats", ok(&lines.join("\n")));
    let found = bench.runtime().usage(&CancellationToken::new()).await.unwrap();
    let usage = |cpu_percent, memory_used_mb, memory_limit_mb| ResourceUsage {
        cpu_percent,
        memory_used_mb,
        memory_limit_mb,
        disk_used_gb: None,
    };
    let expected = BTreeMap::from([
        (id("kinhin-a"), usage(Some(12.5), Some(512), Some(2_048))),
        (id("kinhin-ending"), ResourceUsage::default()),
        (id("kinhin-odd"), usage(None, Some(3), None)),
        (id("kinhin-bare"), ResourceUsage::default()),
    ]);
    assert_eq!(found, expected);
    let calls = bench.docker.calls();
    assert_eq!(calls.len(), 1);
    assert_eq!(calls[0].line(), "stats --no-stream --no-trunc --format {{json .}}");
}

#[tokio::test]
async fn stats_that_cannot_be_read_are_an_error() {
    let bench = Bench::new(HostOs::Linux);
    let cancel = CancellationToken::new();
    bench
        .docker
        .next("stats", [Answer::Result(failure("daemon is down")), Answer::Missing]);
    let error = bench.runtime().usage(&cancel).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "docker: reading container stats failed: daemon is down"
    );
    assert!(bench.runtime().usage(&cancel).await.is_err());

    bench.docker.next("stats", [Answer::Hangs]);
    cancel.cancel();
    assert!(matches!(
        bench.runtime().usage(&cancel).await,
        Err(RuntimeError::Cancelled)
    ));

    let mut bench = Bench::new(HostOs::Linux);
    bench.settings.binary = Some(bench.disk.path().join("gone"));
    let missing = bench.runtime().usage(&CancellationToken::new()).await;
    assert!(missing.unwrap_err().to_string().contains("Docker"));
}
