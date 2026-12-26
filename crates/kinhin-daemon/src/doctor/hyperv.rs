//! The rows about the Hyper-V VMs. They appear when the config uses them. Swift has none.

use kinhin_domain::RuntimeHealth;
use kinhin_schema::rpc::DoctorReplyCheck;

use super::{TokenState, check};

/// The Hyper-V of a config that uses it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct HyperVFindings {
    pub(crate) health: RuntimeHealth,
    /// Whether the password of the Windows in the VMs is stored.
    pub(crate) password: TokenState,
}

pub(super) fn checks(found: &HyperVFindings) -> [DoctorReplyCheck; 2] {
    let (works, detail) = match &found.health {
        RuntimeHealth::Ready => (true, "Hyper-V works, and the switch and the base disk are there"),
        RuntimeHealth::Missing { fix, .. } => (false, fix.as_str()),
        RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why) => (false, why.as_str()),
    };
    let (is_stored, password) = match &found.password {
        TokenState::Stored => (true, "stored; only a VM that starts shows whether it is right"),
        TokenState::Missing => (false, "not stored — run: kinhin auth set --hyperv"),
        TokenState::Unreadable(why) => (false, why.as_str()),
    };
    [
        check("hyperv", "Hyper-V VMs", works, detail, None),
        check(
            "hyperv-password",
            "Password of the Windows in the VMs",
            is_stored,
            password,
            None,
        ),
    ]
}
