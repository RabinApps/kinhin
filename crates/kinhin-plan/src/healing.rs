//! Which repair answers which problem, and when. The deterministic half of `Sources/KinhinKit/Fleet/Healing/`.
//!
//! The engine turns what it sees into [`Signal`]s and carries out what the [`Agent`] decides. Nothing here waits, reads a
//! clock or touches the machine. The texts that come in must have gone through the redactor: they end up in
//! `healing.json` and in the status.

mod agent;
mod budget;
mod idle;
mod journal;
mod playbook;
mod raw;
mod remediation;
mod signal;

pub use agent::{Advice, Agent, Ending, Moment, NotOpen, Order, Policy, Question, Step};
pub use idle::IdleClock;
pub use journal::{Event, Journal, Outcome, Source};
pub use playbook::{Abilities, candidates, instructions, minimum_age, remediations};
pub use remediation::{Remediation, RemediationKind, Tier};
pub use signal::{Evidence, Signal, SignalKind, is_auth_failure};
