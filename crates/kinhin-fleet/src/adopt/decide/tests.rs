//! `StrictAdoptionTests` and the holding part of `FleetRecoveryTests`, as a table.

use kinhin_domain::{InstanceNaming, RuntimeId, Timestamp};
use kinhin_testkit::forge::FakeForge;

use super::*;
use crate::isolation::UNFIT;
use crate::refusals::OneJob;
use crate::settings::tests::{settings, settings_of};

const ID: &str = "kinhin-1797000000-a1b2c3d4";
const HOUR: Duration = Duration::from_hours(1);

struct Case {
    settings: Settings,
    record: VmRecord,
    is_attached: bool,
    listing: Option<Listing>,
    held: Duration,
}

fn case(phase: VmPhase, isolation: &str, runners: i64) -> Case {
    let mut record = VmRecord::new(ID, phase, Timestamp::from_unix_seconds(1_797_000_000.0).unwrap());
    record.platform = Some("main".to_owned());
    record.set_runtime_id(Some(RuntimeId::Docker));
    record.isolation = Some(isolation.to_owned());
    record.runners = Some(runners);
    record.runner_sudo = Some(false);
    Case {
        settings: settings("docker: {image: runner}\nisolation: shared"),
        record,
        is_attached: true,
        listing: Some(Listing::default()),
        held: Duration::ZERO,
    }
}

impl Case {
    fn listing(mut self, listing: Option<Listing>) -> Self {
        self.listing = listing;
        self
    }

    /// What is decided, in one line.
    fn decide(&self) -> String {
        let forge: Arc<dyn Forge> = Arc::new(FakeForge::gitea());
        let names = crate::isolation::runner_names(&self.record, 1);
        let decision = decide(&Finding {
            systems: &Systems::default(),
            record: &self.record,
            account: self.record.platform.as_deref().unwrap(),
            names,
            settings: &self.settings,
            refusals: &self.settings.refusals(|_| OneJob::Held),
            timings: &Timings::default(),
            forge: self.is_attached.then_some(&forge),
            listing: self.listing.as_ref(),
            held: self.held,
        });
        match decision {
            Decision::Hold => "hold".to_owned(),
            Decision::Delete(reason) => format!("delete: {reason}"),
            Decision::Drive { entry, phase, .. } => format!("{entry:?} as {}", phase.as_str()),
        }
    }
}

/// `!` marks a busy runner. An empty text is an empty list.
fn list(runners: &str) -> Listing {
    let runner = |text: &str| {
        let suffix = text.trim_start_matches('!');
        ForgeRunner::online(
            suffix,
            format!("{ID}{}", suffix.trim_start_matches('.')),
            text.starts_with('!'),
        )
    };
    Listing {
        runners: runners.split_whitespace().map(runner).collect(),
        running: None,
    }
}

fn running(jobs: usize) -> Listing {
    Listing {
        runners: Vec::new(),
        running: Some(jobs),
    }
}

#[test]
fn the_forge_says_how_an_instance_goes_on() {
    use VmPhase::{Booting, Busy, Ready, Registering};
    for (phase, isolation, runners, listing, expected) in [
        (Booting, "shared", 1, None, "hold"),
        (Booting, "shared", 1, Some(list("")), "Found as booting"),
        (Registering, "shared", 1, Some(list("")), "Found as booting"),
        (Registering, "shared", 1, Some(list(".")), "Registered as ready"),
        (Booting, "shared", 1, Some(list("!.")), "Registered as busy"),
        (Booting, "strict", 1, Some(list("")), "Found as booting"),
        (
            Registering,
            "strict",
            1,
            Some(list("")),
            "delete: its runner may have run a job already",
        ),
        (Registering, "strict", 1, Some(list(".")), "Registered as ready"),
        // Several runners, some of them missing.
        (Registering, "shared", 2, Some(list("-r1")), "Found as booting"),
        (Registering, "shared", 2, Some(list("!-r1")), "Registered as busy"),
        (Registering, "shared", 2, Some(list("-r1 -r2")), "Registered as ready"),
        (
            Booting,
            "strict",
            2,
            Some(list("-r1")),
            "delete: 1 of 2 runners left; the others may have run a job already",
        ),
        // A server without a runner list.
        (Registering, "shared", 1, Some(running(0)), "Found as booting"),
        (Registering, "shared", 1, Some(running(3)), "Registered as busy"),
        (
            Registering,
            "strict",
            1,
            Some(running(0)),
            "delete: its runner may have run a job already",
        ),
        // Registered before the restart: only watched again, whatever the list says.
        (Ready, "strict", 1, None, "Registered as ready"),
        (Busy, "shared", 1, Some(list("")), "Registered as busy"),
        // Built for less than the account needs now.
        (
            Booting,
            "none",
            1,
            Some(list("")),
            "delete: isolation: built with less than its jobs need",
        ),
    ] {
        let case = case(phase, isolation, runners).listing(listing.clone());
        assert_eq!(case.decide(), expected, "{phase:?} {isolation} {listing:?}");
    }
}

#[test]
fn an_instance_waits_for_its_forge_but_not_for_ever() {
    for (phase, held, expected) in [
        (VmPhase::Booting, HOUR / 2, "hold"),
        (VmPhase::Booting, HOUR, "delete: no main forge attached for 60 minutes"),
        (VmPhase::Busy, HOUR, "hold"),
        (
            VmPhase::Busy,
            HOUR * 6,
            "delete: no main forge attached for 360 minutes",
        ),
    ] {
        let case = Case {
            is_attached: false,
            held,
            ..case(phase, "shared", 1)
        };
        assert_eq!(case.decide(), expected, "{phase:?} after {held:?}");
    }
}

/// `testInstanceOfARemovedAccountIsReleasedAtOnce`
#[test]
fn an_instance_of_an_account_that_is_gone_is_removed() {
    let mut case = case(VmPhase::Ready, "shared", 1);
    case.record.platform = Some("other".to_owned());
    assert_eq!(case.decide(), "delete: account other is no longer configured");
}

#[test]
fn an_instance_of_a_refused_account_is_not_registered() {
    let mut case = case(VmPhase::Booting, "strict", 1);
    case.settings = settings_of(
        "{name: main, forge: gitea, scope: a/b, instance: 'https://10.0.0.1'}",
        "",
    );
    assert_eq!(case.decide(), format!("delete: {UNFIT}"));
}

#[test]
fn only_an_instance_without_a_known_runner_needs_the_list() {
    let naming = InstanceNaming::default();
    assert!(naming.is_generated(ID));
    for phase in VmPhase::ALL {
        let expected = !matches!(phase, VmPhase::Ready | VmPhase::Busy);
        assert_eq!(needs_listing(&case(*phase, "shared", 1).record), expected, "{phase:?}");
    }
}

/// It has no runner yet, or its record is older than its claim.
#[test]
fn an_instance_that_waited_for_a_job_waits_again() {
    for (listing, expected) in [
        (None, "hold"),
        (Some(list("")), "Found as booting"),
        (Some(list(".")), "Registered as ready"),
        (Some(list("!.")), "Registered as busy"),
    ] {
        let mut case = case(VmPhase::Ready, "strict", 1).listing(listing);
        case.record.awaiting_job = Some(true);
        assert_eq!(case.decide(), expected);
    }
}
