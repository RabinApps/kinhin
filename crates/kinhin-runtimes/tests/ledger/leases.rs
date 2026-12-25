use super::*;

#[test]
fn an_instance_is_live_while_its_owner_is_and_dead_afterwards() {
    let bench = Bench::new();
    let (owner, other) = (bench.ledger(), bench.ledger());
    owner.hold(&lease("kinhin-2")).unwrap();
    owner.hold(&lease("kinhin-1")).unwrap();
    other.hold(&lease("kinhin-0")).unwrap();
    other.release_keeping_record("kinhin-0");
    let recorded = other.recorded().unwrap();
    assert_eq!(names(&recorded), ["kinhin-0", "kinhin-1", "kinhin-2"]);
    assert_eq!(names(&other.take_over_dead(|_| true).unwrap()), ["kinhin-0"]);
    other.release("kinhin-0");

    assert_eq!(other.live().unwrap(), [lease("kinhin-1"), lease("kinhin-2")]);
    assert_eq!(owner.live().unwrap(), other.live().unwrap());
    assert_eq!(owner.held_names(), ["kinhin-1", "kinhin-2"]);
    assert!(other.held_names().is_empty());
    assert_eq!(other.take_over_dead(|_| true).unwrap(), []);

    // Closes its files, as the end of its process would.
    drop(owner);
    assert_eq!(other.live().unwrap(), []);
    let taken = other.take_over_dead(|_| true).unwrap();
    assert_eq!(names(&taken), ["kinhin-1", "kinhin-2"]);
}

#[test]
fn a_dead_record_goes_to_one_caller_only() {
    let bench = Bench::new();
    let (first, second) = (bench.ledger(), bench.ledger());
    let old = bench.ledger();
    for name in ["kinhintask-a", "kinhintask-b", "kinhin-1"] {
        old.hold(&lease(name)).unwrap();
    }
    drop(old);

    let is_task = |lease: &Lease| lease.name.starts_with("kinhintask-");
    assert_eq!(
        names(&first.take_over_dead(is_task).unwrap()),
        ["kinhintask-a", "kinhintask-b"]
    );

    assert_eq!(second.take_over_dead(is_task).unwrap(), []);
    assert_eq!(names(&second.live().unwrap()), ["kinhintask-a", "kinhintask-b"]);
    assert_eq!(names(&second.take_over_dead(|_| true).unwrap()), ["kinhin-1"]);
}

#[test]
fn releasing_removes_the_record_or_leaves_it_for_a_sweep() {
    let bench = Bench::new();
    let (owner, other) = (bench.ledger(), bench.ledger());
    owner.hold(&lease("kinhin-gone")).unwrap();
    owner.hold(&lease("kinhin-stuck")).unwrap();

    owner.release("kinhin-gone");
    owner.release_keeping_record("kinhin-stuck");

    assert!(owner.held_names().is_empty());
    assert!(!bench.lease("kinhin-gone").exists());
    assert_eq!(names(&other.take_over_dead(|_| true).unwrap()), ["kinhin-stuck"]);
    // No longer this process's, so it has nothing to say about it.
    owner.release("kinhin-stuck");
    owner.release_keeping_record("kinhin-stuck");
    assert_eq!(names(&owner.live().unwrap()), ["kinhin-stuck"]);
    assert_eq!(bench.logged(), [""; 0]);
}

#[test]
fn holding_again_replaces_the_record_in_place() {
    let bench = Bench::new();
    let (owner, other) = (bench.ledger(), bench.ledger());
    let long = Lease {
        runtime: RuntimeId::AppleContainer,
        is_mac_os: false,
        ..lease("kinhin-1")
    };
    for record in [&long, &lease("kinhin-1")] {
        owner.hold(record).unwrap();

        // Shorter than the one before, and nothing of that is left behind it.
        assert_eq!(other.live().unwrap(), std::slice::from_ref(record));
    }
    assert_eq!(owner.held_names(), ["kinhin-1"]);
}

#[test]
fn a_name_that_another_process_holds_is_refused() {
    let bench = Bench::new();
    let (owner, other) = (bench.ledger(), bench.ledger());
    owner.hold(&lease("kinhin-1")).unwrap();
    let impostor = Lease {
        runtime: RuntimeId::Docker,
        ..lease("kinhin-1")
    };

    let error = other.hold(&impostor).unwrap_err();

    let LedgerError::Write { name, source } = &error else {
        panic!("{error}");
    };
    assert_eq!((&**name, source.kind()), ("kinhin-1", ErrorKind::WouldBlock));
    assert!(other.held_names().is_empty());
    assert_eq!(owner.live().unwrap(), [lease("kinhin-1")]);
}

#[test]
fn a_name_cannot_lead_out_of_the_folder() {
    let bench = Bench::new();
    let ledger = bench.ledger();
    for name in [
        "",
        ".",
        "..",
        "../kinhin-1",
        "a/b",
        r"a\b",
        ".hidden",
        "C:x",
        "a b",
        "é",
    ] {
        let error = ledger.hold(&lease(name)).unwrap_err();
        assert!(matches!(&error, LedgerError::InvalidName(of) if of == name), "{error}");
        assert_eq!(
            error.to_string(),
            format!("'{name}' cannot be the name of an instance record")
        );
    }
    let blocked = SlotLimits { total: 0, ..LINUX };
    let queued = ledger.admit(&lease("kinhin-1"), blocked, &[], Some("../ticket"));
    assert!(matches!(queued, Err(LedgerError::InvalidName(_))));
    assert_eq!(fs::read_dir(bench.directory().join("leases")).unwrap().count(), 0);
    assert_eq!(fs::read_dir(bench.directory()).unwrap().count(), 3);
}

// StateFixtureTests.testInstanceLedgerRecords
#[test]
fn records_that_swift_wrote_are_read() {
    let bench = Bench::new();
    let name = "kinhin-1797000000-a1b2";
    let since = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
    plant(&bench.lease(name), fixture("lease.json"));
    plant(&bench.ticket(name), fixture("ticket.json"));
    let ledger = bench.ledger();
    let owners = [owner_of(&bench.lease(name)), owner_of(&bench.ticket(name))];

    let expected = Lease { since, ..lease(name) };
    assert_eq!(ledger.live().unwrap(), std::slice::from_ref(&expected));
    let (ticket, blockage) = ledger.first_waiting_task(&[]).unwrap().unwrap();
    assert_eq!((&*ticket.name, ticket.is_mac_os, ticket.total), (name, true, 2));
    assert_eq!((ticket.since, blockage), (since, None));

    drop(owners);
    assert_eq!(ledger.first_waiting_task(&[]).unwrap(), None);
    assert_eq!(ledger.take_over_dead(|_| true).unwrap(), [expected]);
}

/// The same fields and values as in the files that Swift wrote, whose decoder does not care how a number is written.
#[test]
fn records_are_written_as_swift_reads_them() {
    let bench = Bench::new();
    let ledger = bench.ledger();
    let name = "kinhin-1797000000-a1b2";
    let record = Lease {
        since: Timestamp::from_unix_seconds(1_797_000_000.0).unwrap(),
        ..lease(name)
    };
    let mac = |name: &str| Occupant {
        name: name.to_owned(),
        is_mac_os: true,
    };
    let limits = SlotLimits { total: 2, ..MAC_OS };
    let refused = ledger
        .admit(&record, limits, &[mac("a"), mac("b")], Some(name))
        .unwrap();
    assert_eq!(refused, Some(Blockage::MacOs { running: 2 }));
    ledger.hold(&record).unwrap();

    for (path, expected) in [(bench.lease(name), "lease.json"), (bench.ticket(name), "ticket.json")] {
        let mut expected: Value = serde_json::from_str(&fixture(expected)).unwrap();
        expected["since"] = expected["since"].as_f64().into();
        assert_eq!(json(&path), expected);
    }
}

#[test]
fn a_corrupt_file_is_removed_unless_its_owner_is_alive() {
    let good = fixture("lease.json");
    let cut = &good[..20];
    let huge = format!("{good}{}", " ".repeat(64 * 1024));
    let unknown = good.replace("tart", "abacus");
    for (what, content) in [
        ("empty", ""),
        ("cut off", cut),
        ("not JSON", "hello"),
        ("an unknown runtime", &unknown),
        ("another name", &good),
        ("huge", &huge),
    ] {
        let bench = Bench::new();
        let path = bench.lease("kinhin-1");
        plant(&path, content);
        let ledger = bench.ledger();
        let owner = owner_of(&path);

        assert_eq!(ledger.live().unwrap(), [], "{what}");
        assert!(path.exists(), "{what}: its owner may be writing it");
        drop(owner);
        assert_eq!(ledger.take_over_dead(|_| true).unwrap(), [], "{what}");
        assert!(!path.exists(), "{what}");
        assert_eq!(bench.logged(), [""; 0], "{what}");
    }
}

#[test]
fn other_files_are_left_alone() {
    let bench = Bench::new();
    let paths = [".json", "notes.txt", "kinhin-1.json.bak"].map(|name| bench.directory().join("leases").join(name));
    for path in &paths {
        plant(path, "hello");
    }

    assert_eq!(bench.ledger().live().unwrap(), []);

    assert!(paths.iter().all(|path| path.exists()));
}

#[cfg(unix)]
#[test]
fn everything_is_for_the_owner_only() {
    use kinhin_core::os::Os;

    let bench = Bench::new();
    let ledger = bench.ledger();
    ledger.hold(&lease("kinhin-1")).unwrap();

    let mode = |path: &Path| SystemOs.metadata(path).unwrap().mode;
    let directory = bench.directory();
    for folder in [&directory, &directory.join("leases"), &directory.join("waiting")] {
        assert_eq!(mode(folder), 0o700, "{}", folder.display());
    }
    for file in [directory.join("ledger.lock"), bench.lease("kinhin-1")] {
        assert_eq!(mode(&file), 0o600, "{}", file.display());
    }
}
