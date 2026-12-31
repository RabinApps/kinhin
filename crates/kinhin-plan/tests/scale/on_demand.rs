//! Accounts whose runners each start for a job that is there, as those of Kinhin Relay.

use kinhin_domain::RuntimeId::{self, Tart};
use kinhin_domain::VmPhase::{Booting, Busy};
use kinhin_plan::scale::{Input, Plan};

use crate::support::{fleet, named, names, record};

/// `relay` has `jobs`, those with an instance too, and `gitea` has `others`.
fn input(jobs: i64, others: i64) -> Input {
    const RUNTIMES: &[RuntimeId] = &[Tart];
    let mut input = fleet(6, RUNTIMES, &[("relay", &[(Tart, jobs)]), ("gitea", &[(Tart, others)])]);
    input.on_demand = names(&["relay"]);
    input.includes_running = names(&["relay"]);
    input
}

fn accounts(input: &Input) -> Vec<String> {
    let slots = Plan::make(input).slots.into_iter();
    slots.map(|slot| slot.account).collect()
}

#[test]
fn a_floor_is_kept_with_the_other_accounts() {
    let mut input = input(1, 0);
    input.bounds.min_runners = 3;
    assert_eq!(accounts(&input), ["relay", "gitea", "gitea"]);
    // Its one job has its instance.
    input.records = vec![record("a", Busy, Some("relay"), Tart)];
    assert_eq!(accounts(&input), ["gitea", "gitea"]);
}

#[test]
fn each_job_gets_an_instance_also_when_the_image_is_known() {
    for has_images in [false, true] {
        let mut input = input(2, 1);
        if has_images {
            let images = |count| named(&[("xcode", count)]);
            input.per_account.images = [("relay".to_owned(), images(2)), ("gitea".to_owned(), images(1))].into();
            input.image_demand = images(3);
        }
        let mut found = accounts(&input);
        found.sort_unstable();
        assert_eq!(found, ["gitea", "relay", "relay"], "{has_images}");
        input.records = vec![
            record("a", Booting, Some("relay"), Tart),
            record("b", Booting, Some("relay"), Tart),
        ];
        for record in &mut input.records {
            record.image = has_images.then(|| "xcode".to_owned());
        }
        assert_eq!(accounts(&input), ["gitea"], "{has_images}");
    }
}

#[test]
fn an_idle_floor_of_an_image_never_waits_with_such_an_account() {
    let mut input = input(1, 0);
    input.per_account.images = [("relay".to_owned(), named(&[]))].into();
    input.records = vec![record("a", Booting, Some("relay"), Tart)];
    input.min_idle = [(kinhin_plan::scale::IdleKey::image("xcode"), 2)].into();
    assert_eq!(accounts(&input), ["gitea", "gitea"]);
}
