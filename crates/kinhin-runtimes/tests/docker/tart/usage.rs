//! `UsageSamplerTests` and `TartProcessSamplesTests`

use std::time::Duration;

use kinhin_domain::{InstanceSize, ResourceUsage, Runtime, RuntimeError};
use tokio_util::sync::CancellationToken;

use super::Mac;
use crate::fake::{Answer, failure, ok};
use crate::id;

const VM: &str = "/System/Library/com.apple.Virtualization.VirtualMachine.xpc/VM";

/// The processes of two VMs, of which the first has used `seconds` of CPU time.
fn table(seconds: u32) -> String {
    format!(
        "1 1024 0:01.00 /opt/tart run --no-graphics kinhin-a\n2 8388608 0:{seconds}.00 {VM}\n\
         3 2097152 0:09.00 /opt/tart run --no-graphics kinhin-b\n4 5 0:01.00 zsh\n"
    )
}

fn mac() -> Mac {
    let mac = Mac::new();
    for (name, runs) in [
        ("kinhin-a", true),
        ("kinhin-b", true),
        ("kinhin-c", true),
        ("kinhin-d", false),
        ("mine", true),
    ] {
        mac.tool().put_container(name, runs);
    }
    mac
}

#[tokio::test(start_paused = true)]
async fn a_vm_is_measured_by_the_process_that_has_its_disk() {
    let mut mac = mac();
    mac.settings.tart_home = Some("/Volumes/x/tart".into());
    mac.tool()
        .next("-axo", [10, 30].map(|seconds| Answer::Result(ok(&table(seconds)))));
    let mut holders = ok("p1\nn/Volumes/x/tart/vms/kinhin-a/disk.img\np2\nn/Volumes/x/tart/vms/kinhin-a/disk.img\n");
    // Nobody has the other one.
    holders.exit_code = 1;
    mac.tool()
        .next("-Fpn", [Answer::Result(holders.clone()), Answer::Result(holders)]);
    let guest = ok("16384\nPages active: 65536.\n");
    mac.tool().next(
        "exec kinhin-a",
        [Answer::Result(guest.clone()), Answer::Result(failure("no"))],
    );
    let runtime = mac.runtime();
    let cancel = CancellationToken::new();
    let first = runtime.usage(&cancel).await.unwrap();
    let measured = |memory| ResourceUsage {
        cpu_percent: None,
        memory_used_mb: Some(memory),
        memory_limit_mb: Some(8192),
        disk_used_gb: Some(20),
    };
    assert_eq!(first[&id("kinhin-a")], measured(1024));
    assert_eq!(first[&id("kinhin-b")], measured(2048));
    assert_eq!(first.len(), 2, "{first:?}");
    tokio::time::advance(Duration::from_secs(10)).await;
    let second = runtime.usage(&cancel).await.unwrap();
    // 20 of the 40 seconds that four CPUs have in ten. Its process has more memory than the VM, which did not answer.
    let expected = ResourceUsage {
        cpu_percent: Some(50.0),
        ..measured(8192)
    };
    assert_eq!(second[&id("kinhin-a")], expected);
    // It was made for a job that asked for more.
    let size = InstanceSize { cpus: 8, memory_gb: 32 };
    runtime.know_sizes([(id("kinhin-a"), size)].into());
    mac.tool().next("-axo", [Answer::Result(ok(&table(1)))]);
    mac.tool().next("-Fpn", [Answer::Missing]);
    let third = &runtime.usage(&cancel).await.unwrap()[&id("kinhin-a")];
    assert_eq!(third.memory_limit_mb, Some(32_768));
}

#[tokio::test(start_paused = true)]
async fn what_cannot_be_measured_is_left_out() {
    let cancel = CancellationToken::new();
    assert!(Mac::new().runtime().usage(&cancel).await.unwrap().is_empty());
    let mac = mac();
    mac.tool().next("-axo", [Answer::Result(ok("4 5 0:01.00 zsh\n"))]);
    assert!(mac.runtime().usage(&cancel).await.unwrap().is_empty());
    mac.tool().next("-axo", [Answer::Result(ok(&table(1)))]);
    mac.tool().next("-Fpn", [Answer::Missing]);
    // The numbers of `tart run` itself, then.
    let usage = mac.runtime().usage(&cancel).await.unwrap();
    assert_eq!(usage[&id("kinhin-a")].memory_used_mb, Some(1));
}

#[tokio::test(start_paused = true)]
async fn a_failure_is_an_error_and_a_cancellation_is_one() {
    let mac = mac();
    let cancel = CancellationToken::new();
    mac.tool()
        .next("-axo", [Answer::Missing, Answer::Result(failure("ps: no"))]);
    assert!(mac.runtime().usage(&cancel).await.is_err());
    let error = mac.runtime().usage(&cancel).await.unwrap_err();
    assert_eq!(error.to_string(), "reading the processes of the VMs failed: ps: no");
    for command in ["-Fpn", "exec"] {
        mac.tool().next("-axo", [Answer::Result(ok(&table(1)))]);
        mac.tool().next(command, [Answer::Hangs]);
        let (runtime, cancel) = (mac.runtime(), CancellationToken::new());
        let (usage, ()) = tokio::join!(runtime.usage(&cancel), async {
            tokio::time::sleep(Duration::from_secs(1)).await;
            cancel.cancel();
        });
        assert!(matches!(usage, Err(RuntimeError::Cancelled)), "{command}: {usage:?}");
    }
}
