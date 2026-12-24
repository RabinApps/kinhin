//! Applies a [`Confinement`] to this process and turns it into the runner's shell. `OutsideRunnerLandlock.enforce` and
//! `OutsideRunnerExecCommand`.

use std::os::unix::process::CommandExt as _;
use std::path::Path;
use std::process::Command;

use landlock::{
    ABI, Access as _, AccessFs, AccessNet, BitFlags, CompatLevel, Compatible as _, NetPort, PathBeneath, PathFd,
    PathFdError, Ruleset, RulesetAttr as _, RulesetCreatedAttr as _, RulesetError, RulesetStatus,
};

use crate::Error;
use crate::confinement::Confinement;

/// The rights over files that the rules decide about, where the kernel knows them. Those of the first version are
/// required, so that a kernel without Landlock is an error.
const FILES: ABI = ABI::V3;
/// The first version that limits TCP. Below it the runner's own network, which holds only loopback, is the limit.
const TCP: ABI = ABI::V4;

/// Why there are no rules, in words.
struct Why(String);

impl From<RulesetError> for Why {
    fn from(error: RulesetError) -> Self {
        Self(error.to_string())
    }
}

impl From<PathFdError> for Why {
    fn from(error: PathFdError) -> Self {
        Self(error.to_string())
    }
}

/// Restricts this thread and all it starts from here on, for good.
///
/// # Errors
/// [`Error::NoLandlock`] when the kernel has no Landlock or a rule cannot be made. The runner must not start then.
pub fn enforce(rules: &Confinement) -> Result<(), Error> {
    let status = restrict(rules).and_then(|status| require(&status));
    status.map_err(|Why(reason)| Error::NoLandlock(reason))
}

/// Whether this kernel has Landlock, turned on. Restricts nothing.
#[must_use]
pub fn is_available() -> bool {
    let ruleset = Ruleset::default().set_compatibility(CompatLevel::HardRequirement);
    let ruleset = ruleset.handle_access(AccessFs::from_all(ABI::V1));
    ruleset.and_then(Ruleset::create).is_ok()
}

fn restrict(rules: &Confinement) -> Result<RulesetStatus, Why> {
    // Not the crate's `from_read`, which holds the right to run a file too.
    let read = AccessFs::ReadFile | AccessFs::ReadDir;
    let kinds = [
        (&rules.read, read),
        (&rules.execute, read | AccessFs::Execute),
        (&rules.write, read | AccessFs::from_write(FILES)),
    ];
    let paths = kinds
        .into_iter()
        .flat_map(|(paths, rights)| paths.iter().map(move |path| allow(path, rights)));
    let ports = rules.ports.iter();
    let ports = ports.map(|port| Ok::<_, Why>(NetPort::new(*port, AccessNet::from_all(TCP))));
    let ruleset = Ruleset::default()
        .set_compatibility(CompatLevel::HardRequirement)
        .handle_access(AccessFs::from_all(ABI::V1))
        .map(|ruleset| ruleset.set_compatibility(CompatLevel::BestEffort))
        .and_then(|ruleset| ruleset.handle_access(AccessFs::from_all(FILES)))
        .and_then(|ruleset| ruleset.handle_access(AccessNet::from_all(TCP)))
        .and_then(Ruleset::create);
    ruleset
        .map_err(Why::from)
        .and_then(|ruleset| ruleset.add_rules(paths))
        .and_then(|ruleset| ruleset.add_rules(ports))
        .and_then(|ruleset| ruleset.restrict_self().map_err(Why::from))
        .map(|status| status.ruleset)
}

/// A rule for `path` and all below it. The rights that only a folder has are left out for anything else.
fn allow(path: &str, rights: BitFlags<AccessFs>) -> Result<PathBeneath<PathFd>, Why> {
    let rights = if Path::new(path).is_dir() {
        rights
    } else {
        rights & AccessFs::from_file(FILES)
    };
    let place = PathFd::new(path).map_err(Why::from);
    place.map(|place| PathBeneath::new(place, rights))
}

fn require(status: &RulesetStatus) -> Result<(), Why> {
    if *status == RulesetStatus::NotEnforced {
        Err(Why("this kernel has no Landlock, or has it turned off".to_owned()))
    } else {
        Ok(())
    }
}

/// `kinhin __outside-runner-exec [options] -- program [arguments]`: confines this process and becomes `program`. Returns
/// only when it did not, with the exit status and the reason.
#[must_use]
pub fn become_confined(arguments: &[String]) -> (u8, String) {
    let ready = Confinement::parse(arguments).and_then(|(rules, command)| enforce(&rules).map(|()| command));
    match ready {
        Ok(command) => {
            let mut words = command.iter();
            let program = words.next().map(String::as_str).unwrap_or_default();
            let error = Command::new(program).args(words).exec();
            (127, format!("cannot run {program}: {error}"))
        }
        Err(error) => (1, error.to_string()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rules_that_the_kernel_refuses_have_a_reason() {
        let Why(reason) = Ruleset::default().create().map_err(Why::from).err().unwrap();
        assert!(!reason.is_empty());
    }

    #[test]
    fn a_kernel_that_enforces_nothing_is_refused() {
        let answers = [
            RulesetStatus::NotEnforced,
            RulesetStatus::PartiallyEnforced,
            RulesetStatus::FullyEnforced,
        ];
        assert_eq!(answers.map(|status| require(&status).is_ok()), [false, true, true]);
    }
}
