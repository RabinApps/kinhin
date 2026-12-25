//! What the ledger does when the machine refuses something.

use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::os::Call;

use super::*;

const DENIED: ErrorKind = ErrorKind::PermissionDenied;

#[test]
fn a_full_disk_leaves_a_name_that_is_held_without_a_record() {
    let bench = Bench::new();
    let (owner, os) = bench.faulty();
    let other = bench.ledger();
    os.limit_transfers(10);
    os.fail(Call::WriteAt, 2, ErrorKind::StorageFull);

    let error = owner.hold(&lease("kinhin-1")).unwrap_err();

    assert!(matches!(&error, LedgerError::Write { source, .. } if source.kind() == ErrorKind::StorageFull));
    let expected = "the instance record of kinhin-1 cannot be written: ";
    assert!(error.to_string().starts_with(expected), "{error}");
    assert_eq!(error.category(), ErrorCategory::Other);
    assert_eq!(fs::read(bench.lease("kinhin-1")).unwrap().len(), 10);
    // As in Swift: it is neither counted nor swept while this process lives, until it is written again or released.
    assert_eq!(owner.held_names(), ["kinhin-1"]);
    assert_eq!(other.live().unwrap(), []);
    assert_eq!(other.take_over_dead(|_| true).unwrap(), []);

    owner.hold(&lease("kinhin-1")).unwrap();
    assert_eq!(other.live().unwrap(), [lease("kinhin-1")], "ten bytes at a time");
    owner.release("kinhin-1");
    assert!(!bench.lease("kinhin-1").exists());
}

#[test]
fn a_write_that_moves_nothing_or_cannot_cut_the_file_is_an_error() {
    let bench = Bench::new();
    let (ledger, os) = bench.faulty();
    let write = || match ledger.hold(&lease("kinhin-1")) {
        Err(LedgerError::Write { source, .. }) => Some(source.kind()),
        other => {
            other.unwrap();
            None
        }
    };

    os.fail(Call::Truncate, 1, DENIED);
    assert_eq!(write(), Some(DENIED));
    os.fail(Call::WriteAt, 1, ErrorKind::Interrupted);
    assert_eq!(write(), None, "an interrupted write is tried again");
    os.limit_transfers(0);
    assert_eq!(write(), Some(ErrorKind::WriteZero));
}

#[test]
fn a_ledger_that_cannot_be_locked_or_read_admits_no_one() {
    type Use = fn(&InstanceLedger) -> Result<(), LedgerError>;
    let uses: [(&str, Use, usize); 6] = [
        ("hold", |ledger| ledger.hold(&lease("kinhin-1")), 0),
        ("live", |ledger| ledger.live().map(drop), 1),
        ("recorded", |ledger| ledger.recorded().map(drop), 1),
        ("take over", |ledger| ledger.take_over_dead(|_| true).map(drop), 1),
        (
            "admit",
            |ledger| ledger.admit(&lease("kinhin-1"), LINUX, &[], Some("fleet-0")).map(drop),
            2,
        ),
        ("first waiting", |ledger| ledger.first_waiting_task(&[]).map(drop), 2),
    ];
    for (what, action, folders_read) in uses {
        let bench = Bench::new();
        let waiter = bench.ledger();
        assert!(admit(&waiter, "waiter", SlotLimits { total: 0, ..LINUX }, 0).is_some());
        let (ledger, os) = bench.faulty();

        os.act_as(501);
        os.report_owner(502);
        let error = action(&ledger).unwrap_err();
        assert!(matches!(error, LedgerError::Folder(_)), "{what}: {error}");
        assert_eq!(
            error.to_string(),
            "the instance ledger cannot be used: a private directory belongs to another user (uid 502); not using it"
        );
        os.act_as(502);

        os.fail(Call::LockExclusive, 1, DENIED);
        let error = action(&ledger).unwrap_err();
        assert!(
            matches!(&error, LedgerError::Lock(source) if source.kind() == DENIED),
            "{what}: {error}"
        );

        for nth in 1..=folders_read {
            os.fail(Call::ReadDir, nth, DENIED);
            let error = action(&ledger).unwrap_err();
            assert!(
                matches!(&error, LedgerError::Read(source) if source.kind() == DENIED),
                "{what}: {error}"
            );
        }
        assert!(ledger.held_names().is_empty(), "{what}");
        assert!(!bench.lease("kinhin-1").exists(), "{what}");
    }
}

#[test]
fn an_admission_that_cannot_be_written_is_an_error() {
    let bench = Bench::new();
    let (ledger, os) = bench.faulty();
    for total in [0, 1] {
        os.fail(Call::WriteAt, 1, ErrorKind::StorageFull);
        let limits = SlotLimits { total, ..LINUX };
        let error = ledger.admit(&lease("kinhin-1"), limits, &[], Some("fleet-0"));
        assert!(matches!(error, Err(LedgerError::Write { .. })), "{total}");
    }
}

#[test]
fn a_dead_record_that_cannot_be_locked_is_not_taken_over() {
    let bench = Bench::new();
    plant(&bench.lease("kinhin-1797000000-a1b2"), fixture("lease.json"));
    let (ledger, os) = bench.faulty();
    os.fail(Call::TryLockExclusive, 1, DENIED);

    assert!(matches!(
        ledger.take_over_dead(|_| true),
        Err(LedgerError::Write { .. })
    ));

    assert!(ledger.held_names().is_empty());
    assert_eq!(bench.ledger().take_over_dead(|_| true).unwrap().len(), 1);
}

#[test]
fn a_record_that_cannot_be_checked_reads_as_live() {
    let bench = Bench::new();
    plant(&bench.lease("kinhin-1797000000-a1b2"), fixture("lease.json"));
    let (ledger, os) = bench.faulty();
    os.fail(Call::TryLockShared, 1, DENIED);

    assert_eq!(ledger.live().unwrap().len(), 1);
}

#[test]
fn a_file_that_cannot_be_removed_is_logged() {
    let bench = Bench::new();
    let (ledger, os) = bench.faulty();
    let corrupt = bench.lease("kinhin-corrupt");
    plant(&corrupt, "{");
    let dead = bench.ledger();
    assert!(admit(&dead, "dead", SlotLimits { total: 0, ..LINUX }, 0).is_some());
    drop(dead);
    ledger.hold(&lease("kinhin-1")).unwrap();
    assert!(admit(&ledger, "mine", SlotLimits { total: 0, ..LINUX }, 0).is_some());
    plant(&corrupt, "{");
    let refuse = || os.fail(Call::RemoveFile, 1, DENIED);

    refuse();
    ledger.live().unwrap();
    refuse();
    ledger.release("kinhin-1");
    refuse();
    ledger.withdraw("kinhintask-mine");
    // What was let go of without being removed is what a dead process leaves.
    refuse();
    ledger.first_waiting_task(&[]).unwrap();

    let reason = io::Error::from(DENIED);
    assert_eq!(
        bench.logged(),
        [
            format!("instances: removing kinhin-corrupt.json failed: {reason}"),
            format!("instances: removing the lease of kinhin-1 failed: {reason}"),
            format!("instances: removing the ticket kinhintask-mine failed: {reason}"),
            format!("instances: removing the ticket kinhintask-mine failed: {reason}"),
        ]
    );
    assert!(ledger.held_names().is_empty());
    assert_eq!(names(&bench.ledger().take_over_dead(|_| true).unwrap()), ["kinhin-1"]);
}

#[test]
fn giving_up_a_ticket_on_a_broken_ledger_is_logged() {
    let bench = Bench::new();
    let (ledger, os) = bench.faulty();
    let reason = io::Error::from(DENIED);

    os.fail(Call::LockExclusive, 1, DENIED);
    ledger.withdraw("kinhintask-a");
    os.fail(Call::ReadDir, 1, DENIED);
    ledger.withdraw_fleet_tickets(0);

    assert_eq!(
        bench.logged(),
        [
            format!(
                "instances: withdrawing the ticket kinhintask-a failed: the instance ledger cannot be locked: {reason}"
            ),
            format!("instances: withdrawing the fleet's tickets failed: the instance ledger cannot be read: {reason}"),
        ]
    );
}
