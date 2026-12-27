//! What `ps` says.

use std::process::{Command, Stdio};

use kinhin_outside::mac::processes::{read, send, table};
use kinhin_outside::process_table::ProcessIdentity;
use rustix::process::Signal;

#[test]
fn a_process_is_told_by_its_number_and_its_start() {
    let own = read(i32::try_from(std::process::id()).unwrap()).unwrap();
    assert!(own.session > 0 && own.parent > 0);
    assert!(table().iter().any(|process| process.identity == own.identity));
    assert_eq!(read(-1), None);

    let mut child = Command::new("sleep").arg("60").stdin(Stdio::null()).spawn().unwrap();
    let started = read(i32::try_from(child.id()).unwrap()).unwrap().identity;
    let other = ProcessIdentity {
        start_seconds: started.start_seconds - 60,
        ..started
    };
    send(&other, Signal::KILL);
    assert!(child.try_wait().unwrap().is_none());
    send(&started, Signal::KILL);
    assert!(!child.wait().unwrap().success());
}
