//! A test that starts a real runtime ends at once. This one starts itself again to see that.

use std::env;

use kinhin_core::runtime_guard::REFUSED;

use super::*;

/// Holds what the second one starts.
const LINE: &str = "KINHIN_TEST_STARTS";

#[tokio::test]
async fn a_real_runtime_ends_the_test() {
    if let Ok(line) = env::var(LINE) {
        let mut words = line.split(' ');
        let command = Command::new(words.next().unwrap(), words);
        panic!("it went on: {:?}", run(&command).await);
    }
    for (line, tool) in [
        ("docker --version", "docker"),
        ("/usr/bin/env -i tart --version", "tart"),
    ] {
        let output = std::process::Command::new(env::current_exe().unwrap())
            .args(["--exact", "guarded::a_real_runtime_ends_the_test", "--nocapture"])
            .env(LINE, line)
            .output()
            .unwrap();
        let errors = String::from_utf8(output.stderr).unwrap();
        assert_eq!(output.status.code(), Some(REFUSED), "{errors}");
        assert!(
            errors.contains(&format!("a test started the real {tool}. ")),
            "{errors}"
        );
    }
}
