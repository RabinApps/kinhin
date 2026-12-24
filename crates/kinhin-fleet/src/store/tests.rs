//! `FleetStoreTests` and `StoreHandOverTests`.

use std::io;
use std::path::Path;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::LogOptions;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{Timestamp, VmPhase};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;

use super::*;

struct Fixture {
    folder: TempDir,
    os: Arc<FaultyOs>,
    log: Log,
}

impl Fixture {
    fn new() -> Self {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let (log, _writer) = Log::new(
            LogOptions::default(),
            redactor,
            Arc::new(SystemClock::new()),
            Box::new(io::sink()),
        );
        Self {
            folder: tempfile::tempdir().unwrap(),
            os: Arc::new(FaultyOs::new()),
            log,
        }
    }

    fn file(&self) -> PathBuf {
        self.folder.path().join("fleet.json")
    }

    fn open(&self) -> (Store, Option<SetAside>) {
        let now = Now::new(Arc::new(SystemClock::new())).unwrap();
        Store::open(Arc::<FaultyOs>::clone(&self.os), now, self.log.clone(), self.file())
    }

    fn on_disk(&self) -> Vec<VmRecord> {
        read(&self.file())
    }
}

fn read(file: &Path) -> Vec<VmRecord> {
    serde_json::from_slice(&std::fs::read(file).unwrap()).unwrap()
}

/// From long ago, so that a new date shows.
fn record(id: &str) -> VmRecord {
    VmRecord::new(
        id,
        VmPhase::Booting,
        Timestamp::from_unix_seconds(1_700_000_000.0).unwrap(),
    )
}

/// `testPersistedFileMatchesLatestState`
#[test]
fn records_are_kept_across_a_restart_in_the_order_they_were_made() {
    let fixture = Fixture::new();
    let (store, set_aside) = fixture.open();
    assert_eq!(set_aside, None);
    assert_eq!(store.all(), []);
    for id in ["kinhin-b", "kinhin-a", "kinhin-c"] {
        store.upsert(record(id));
    }
    let mut changed = record("kinhin-a");
    changed.phase = VmPhase::Busy;
    store.upsert(changed.clone());
    store.remove("kinhin-c");

    let (again, _) = fixture.open();
    assert_eq!(again.all(), [record("kinhin-b"), changed.clone()]);
    assert_eq!(again.get("kinhin-a"), Some(changed));
    assert_eq!(again.get("kinhin-c"), None);
    again.replace_all(vec![record("kinhin-d")]);
    assert_eq!(fixture.on_disk(), [record("kinhin-d")]);
}

/// `testUpdateNeverResurrectsARemovedRecord`, `testNoOpUpdateDoesNotRestampOrWrite`
#[test]
fn an_update_changes_only_what_is_there_and_different() {
    let fixture = Fixture::new();
    let (store, _) = fixture.open();
    store.upsert(record("kinhin-a"));
    let writes = fixture.os.count(Call::Rename);

    let make_ready = |record: &mut VmRecord| record.phase = VmPhase::Ready;
    assert!(!store.update("kinhin-gone", make_ready));
    assert!(!store.update("kinhin-a", |record| record.phase = VmPhase::Booting));
    assert_eq!(fixture.os.count(Call::Rename), writes);
    assert_eq!(store.all(), [record("kinhin-a")]);

    assert!(store.update("kinhin-a", make_ready));
    let updated = store.get("kinhin-a").unwrap();
    assert_eq!(updated.phase, VmPhase::Ready);
    assert!(updated.updated_at > record("kinhin-a").updated_at);
    assert_eq!(fixture.on_disk(), [updated]);
}

/// `testConcurrentUpdatesAreNotLost`
#[test]
fn what_is_on_disk_is_the_result_of_every_change() {
    let fixture = Fixture::new();
    let (store, _) = fixture.open();
    std::thread::scope(|scope| {
        for thread in 0..4 {
            let store = &store;
            scope.spawn(move || {
                for index in 0..10 {
                    let id = format!("kinhin-{thread}{index}");
                    store.upsert(record(&id));
                    store.update(&id, |record| record.phase = VmPhase::Busy);
                }
            });
        }
    });
    let records = store.all();
    assert_eq!(records.len(), 40);
    assert!(records.iter().all(|record| record.phase == VmPhase::Busy));
    assert_eq!(fixture.on_disk(), records);
}

/// `testCorruptFileIsQuarantinedAndSurvivesTheNextSave`
#[test]
fn an_unreadable_file_is_kept_beside_the_new_one() {
    let fixture = Fixture::new();
    std::fs::write(fixture.file(), "{not json").unwrap();
    let (store, set_aside) = fixture.open();
    let set_aside = set_aside.unwrap();
    assert!(set_aside.message().ends_with(&format!(
        "the unreadable file is kept at {}",
        set_aside.kept_at.display()
    )));
    store.upsert(record("kinhin-a"));
    assert_eq!(std::fs::read(&set_aside.kept_at).unwrap(), b"{not json");
    assert_eq!(fixture.on_disk().len(), 1);
}

/// `StoreHandOverTests`, `testCorruptFileAtReloadKeepsRecordsAndQuarantines`
#[test]
fn a_reload_takes_what_another_engine_wrote_unless_it_is_unreadable() {
    let fixture = Fixture::new();
    let (ours, _) = fixture.open();
    let (theirs, _) = fixture.open();
    theirs.upsert(record("kinhin-a"));
    assert_eq!(ours.reload(), None);
    assert_eq!(ours.all(), [record("kinhin-a")]);

    std::fs::write(fixture.file(), "[").unwrap();
    fixture.os.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    let set_aside = ours.reload().unwrap();
    assert_eq!(set_aside.kept_at, fixture.file(), "it could not be moved");
    assert_eq!(ours.all(), [record("kinhin-a")]);
}

/// Swift only logs it.
#[test]
fn a_failed_write_is_told_until_one_succeeds() {
    let fixture = Fixture::new();
    let (store, _) = fixture.open();
    fixture.os.fail(Call::Rename, 1, io::ErrorKind::StorageFull);
    store.upsert(record("kinhin-a"));
    let failure = store.failure().unwrap();
    assert!(failure.starts_with("persisting 1 VM record(s) failed: "), "{failure}");
    assert_eq!(store.all().len(), 1);

    store.upsert(record("kinhin-b"));
    assert_eq!(store.failure(), None);
    assert_eq!(fixture.on_disk().len(), 2);
}

/// The fixture both engines read (`docs/state-format.md`).
#[test]
fn a_file_the_swift_engine_wrote_is_read_and_written_back() {
    let fixture = Fixture::new();
    let swift = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state/fleet.json");
    std::fs::copy(&swift, fixture.file()).unwrap();
    let (store, set_aside) = fixture.open();
    assert_eq!(set_aside, None);
    assert!(!store.all().is_empty());
    store.replace_all(store.all());
    assert_eq!(read(&fixture.file()), read(&swift));
}
