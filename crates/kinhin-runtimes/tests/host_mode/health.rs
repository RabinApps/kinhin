//! What keeps a runner from starting before anything was tried.

use std::fs;
use std::io::ErrorKind;

use kinhin_domain::{HostSandboxMode, Runtime, RuntimeHealth};
use kinhin_runtimes::Error;
use kinhin_testkit::os::Call;

use crate::bench::{Bench, provider};

pub async fn it_needs_the_runner_agent() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    let runtime = bench.runtime();
    assert_eq!(runtime.health().await, RuntimeHealth::Ready);
    bench.files.fail(Call::CheckExecutable, 1, ErrorKind::PermissionDenied);
    let RuntimeHealth::Broken(reason) = runtime.health().await else {
        panic!("not broken");
    };
    assert!(
        reason.starts_with("host: looking for the runner agent failed"),
        "{reason}"
    );

    let agent = bench.install("gitea-runner");
    fs::remove_file(&agent).unwrap();
    let RuntimeHealth::Missing { fix, .. } = runtime.health().await else {
        panic!("not missing");
    };
    assert!(fix.starts_with("kinhin setup repair host-agent "), "{fix}");
    let error = bench.provision().await.unwrap_err();
    assert!(matches!(provider(&error), Error::HostAgentMissing(path) if *path == agent));
    assert!(!bench.folder().exists());

    // That of any forge will do. Whether it is the right one shows when a runner registers.
    bench.install_github();
    assert_eq!(runtime.health().await, RuntimeHealth::Ready);
}

pub async fn isolation_is_refused_or_warned_about() {
    let disk = tempfile::tempdir().unwrap();
    let mut bench = Bench::on(disk.path(), String::new());
    bench.settings.sandbox = HostSandboxMode::Refuse("host route acme/web".to_owned());
    let error = bench.provision().await.unwrap_err().to_string();
    assert!(
        error.starts_with("host route acme/web asks for isolation on the host"),
        "{error}"
    );
    assert!(!bench.folder().exists());

    bench.settings.sandbox = HostSandboxMode::Warn(vec!["acme/web".to_owned(), "acme/api".to_owned()]);
    bench.provision().await.unwrap();
    let logged = bench.log.recent(10);
    let [entry] = logged.as_slice() else {
        panic!("{logged:?}");
    };
    assert!(
        entry
            .message
            .starts_with("host routes acme/web, acme/api run unisolated"),
        "{}",
        entry.message
    );
}
