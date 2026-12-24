//! Which account an instance without one in its record is for: `fleet.json` was lost, or a crash came before it was
//! written. Swift takes such an instance over for its first account, or removes it.
//!
//! Only a forge can tell, and removing an instance that runs a job would end the job. One that runs none is removed: how
//! it was built is not known either.

use std::time::Duration;

use kinhin_domain::InstanceId;

use super::decide::Listing;
use crate::isolation::instance_of_runner;

/// What the forges say about such an instance.
#[derive(Debug, PartialEq, Eq)]
pub(super) enum Claim {
    /// One of them does not say yet.
    Unclear,
    /// It runs a job of this account.
    Busy(String),
    /// None of them has a job in it, or nobody could tell for too long.
    Nobody,
}

/// Goes through what each account's forge answered; `None` when it did not. After `limit` no job can run any more, so
/// `held`, the time the instance has waited, ends the wait then.
pub(super) fn claim<'a>(
    id: &InstanceId,
    answers: impl Iterator<Item = (&'a str, Option<&'a Listing>)>,
    held: Duration,
    limit: Duration,
) -> Claim {
    let mut is_clear = true;
    for (account, listing) in answers {
        let runners = listing.map(|listing| listing.runners.as_slice()).unwrap_or_default();
        let mut own = runners
            .iter()
            .filter(|runner| instance_of_runner(&runner.name) == id.as_str());
        if own.any(|runner| runner.busy) {
            return Claim::Busy(account.to_owned());
        }
        // A server without a runner list only says how many jobs run, so any of them can be in this instance.
        is_clear &= listing.is_some_and(|listing| listing.running.unwrap_or_default() == 0);
    }
    if is_clear || held >= limit {
        Claim::Nobody
    } else {
        Claim::Unclear
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{ForgeRunner, InstanceNaming};

    use super::*;

    const ID: &str = "kinhin-1797000000-a1b2c3d4";
    const LIMIT: Duration = Duration::from_hours(6);

    fn listing(name: &str, busy: bool, running: Option<usize>) -> Listing {
        Listing {
            runners: vec![ForgeRunner::online("1", name, busy)],
            running,
        }
    }

    #[test]
    fn only_a_forge_with_a_job_in_it_claims_an_instance() {
        let id = InstanceNaming::default().existing_instance_id(ID).unwrap();
        let second = format!("{ID}-r2");
        let empty = || Some(Listing::default());
        let busy = || Claim::Busy("b".to_owned());
        for (first, other, held, expected) in [
            (empty(), empty(), Duration::ZERO, Claim::Nobody),
            (empty(), Some(listing(ID, true, None)), Duration::ZERO, busy()),
            (empty(), Some(listing(&second, true, None)), Duration::ZERO, busy()),
            // Another forge need not answer for that.
            (None, Some(listing(ID, true, None)), Duration::ZERO, busy()),
            (empty(), Some(listing(ID, false, None)), Duration::ZERO, Claim::Nobody),
            (
                empty(),
                Some(listing("somebody", true, None)),
                Duration::ZERO,
                Claim::Nobody,
            ),
            (None, empty(), Duration::ZERO, Claim::Unclear),
            (None, empty(), LIMIT, Claim::Nobody),
            // A server without a runner list.
            (
                empty(),
                Some(listing("other", false, Some(1))),
                Duration::ZERO,
                Claim::Unclear,
            ),
            (
                empty(),
                Some(listing("other", false, Some(0))),
                Duration::ZERO,
                Claim::Nobody,
            ),
        ] {
            let answers = [("a", first.as_ref()), ("b", other.as_ref())];
            assert_eq!(claim(&id, answers.into_iter(), held, LIMIT), expected, "{answers:?}");
        }
    }
}
