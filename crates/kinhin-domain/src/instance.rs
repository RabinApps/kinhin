//! Instance names: the prefix that marks them as kinhin's, and the checked [`InstanceId`].

use std::fmt;

use crate::Timestamp;

const DEFAULT_PREFIX: &str = "kinhin-";
/// The prefix before the rename. Recognised as ours, but only alongside the default prefix.
const LEGACY_PREFIX: &str = "orchard-";

/// The prefix on the names of task instances.
const TASK_PREFIX: &str = "kinhintask-";

/// The prefix on the names of the containers and VMs in which an image is made.
const BAKE_PREFIX: &str = "kinhin-prepare-tmp-";

/// Whether this is a debug build. Only one honours `KINHIN_INSTANCE_PREFIX`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BuildKind {
    /// Built with debug assertions.
    Debug,
    /// Everything users run.
    Release,
}

impl BuildKind {
    /// The kind of this build.
    pub const CURRENT: Self = if cfg!(debug_assertions) {
        Self::Debug
    } else {
        Self::Release
    };
}

/// The prefix on every instance name kinhin mints, and the test for names that belong to this fleet. Release builds
/// always use `kinhin-`; a debug build can override it so the e2e suite's daemon mints and recognises only its own.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InstanceNaming {
    prefix: String,
}

/// An unusable `KINHIN_INSTANCE_PREFIX`. The process must stop on it: falling back to `kinhin-` would let a debug
/// daemon adopt and delete the fleet's own instances.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("KINHIN_INSTANCE_PREFIX must be 2-16 lowercase letters or digits ending in '-', got '{0}'")]
pub struct InvalidInstancePrefix(pub String);

/// A name that is not an instance of this fleet.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("'{0}' is not a VM managed by kinhin")]
pub struct InvalidInstanceId(pub String);

impl Default for InstanceNaming {
    fn default() -> Self {
        Self {
            prefix: DEFAULT_PREFIX.to_owned(),
        }
    }
}

impl InstanceNaming {
    /// The naming for a build, given the value of `KINHIN_INSTANCE_PREFIX`.
    ///
    /// # Errors
    /// [`InvalidInstancePrefix`] when a debug build is given a prefix that breaks the rule in its message.
    pub fn resolve(override_prefix: Option<&str>, build: BuildKind) -> Result<Self, InvalidInstancePrefix> {
        let Some(prefix) = override_prefix.filter(|prefix| !prefix.is_empty() && build == BuildKind::Debug) else {
            return Ok(Self::default());
        };
        let name = prefix.strip_suffix('-').unwrap_or_default();
        let is_valid = name.starts_with(|first: char| first.is_ascii_lowercase())
            && (2..=16).contains(&name.len())
            && name
                .bytes()
                .all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit());
        if is_valid {
            Ok(Self {
                prefix: prefix.to_owned(),
            })
        } else {
            Err(InvalidInstancePrefix(prefix.to_owned()))
        }
    }

    /// The names of the containers and VMs of tasks. They never start with the prefix of a fleet, which would take them
    /// for runners.
    #[must_use]
    pub fn tasks() -> Self {
        Self {
            prefix: TASK_PREFIX.to_owned(),
        }
    }

    /// The names of the containers and VMs in which an image is made. They start with the prefix of a fleet, as in Swift, but
    /// never look as if a fleet had generated them, so it leaves them alone.
    #[must_use]
    pub fn bakes() -> Self {
        Self {
            prefix: BAKE_PREFIX.to_owned(),
        }
    }

    /// The prefix, with its final `-`.
    #[must_use]
    pub fn prefix(&self) -> &str {
        &self.prefix
    }

    /// Whether a runtime's instance name belongs to this fleet: the current prefix, or the one before the rename.
    #[must_use]
    pub fn is_ours(&self, name: &str) -> bool {
        self.own_part(name).is_some()
    }

    /// Whether `name` has the shape of the names kinhin generates, `<prefix><unix seconds>-<hex>`: an instance nobody
    /// named by hand.
    #[must_use]
    pub fn is_generated(&self, name: &str) -> bool {
        let Some((seconds, suffix)) = name.strip_prefix(&self.prefix).and_then(|rest| rest.split_once('-')) else {
            return false;
        };
        (9..=11).contains(&seconds.len())
            && seconds.bytes().all(|byte| byte.is_ascii_digit())
            && (4..=8).contains(&suffix.len())
            && suffix.bytes().all(|byte| matches!(byte, b'0'..=b'9' | b'a'..=b'f'))
    }

    /// Checks a name against the current prefix. Use it for a name from outside, such as an RPC argument.
    ///
    /// # Errors
    /// [`InvalidInstanceId`] unless the name is the prefix and then one or more of `A-Z a-z 0-9 . _ -`, without `..`.
    pub fn instance_id(&self, name: &str) -> Result<InstanceId, InvalidInstanceId> {
        Self::checked(name, name.strip_prefix(&self.prefix))
    }

    /// Checks the name of an instance that already exists: as [`InstanceNaming::instance_id`], and also with the prefix
    /// from before the rename, so an instance an old build started can still be watched and removed.
    ///
    /// # Errors
    /// [`InvalidInstanceId`], as [`InstanceNaming::instance_id`].
    pub fn existing_instance_id(&self, name: &str) -> Result<InstanceId, InvalidInstanceId> {
        Self::checked(name, self.own_part(name))
    }

    /// A new name, `<prefix><unix seconds>-<8 hex digits>`. Names are drawn in bursts within one second, so `entropy`
    /// must be 32 random bits.
    #[must_use]
    pub fn mint(&self, now: Timestamp, entropy: u32) -> InstanceId {
        // Adding 0.0 turns -0.0 into 0.0, which would print as "-0".
        let seconds = now.unix_seconds().trunc() + 0.0;
        InstanceId(format!("{}{seconds:.0}-{entropy:08x}", self.prefix))
    }

    /// What follows one of our prefixes.
    fn own_part<'a>(&self, name: &'a str) -> Option<&'a str> {
        let legacy = || {
            name.strip_prefix(LEGACY_PREFIX)
                .filter(|_| self.prefix == DEFAULT_PREFIX)
        };
        name.strip_prefix(&self.prefix).or_else(legacy)
    }

    fn checked(name: &str, own_part: Option<&str>) -> Result<InstanceId, InvalidInstanceId> {
        let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b'-');
        let is_valid =
            own_part.is_some_and(|part| !part.is_empty() && part.bytes().all(is_plain) && !name.contains(".."));
        if is_valid {
            Ok(InstanceId(name.to_owned()))
        } else {
            Err(InvalidInstanceId(name.to_owned()))
        }
    }
}

/// The name of one of this fleet's instances, safe as a path segment and as a shell word. Made by [`InstanceNaming`],
/// which knows the prefix.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct InstanceId(String);

impl InstanceId {
    /// The name as text.
    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Display for InstanceId {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str(&self.0)
    }
}

#[cfg(test)]
mod tests {
    use proptest::prelude::*;

    use super::*;

    fn at(unix_seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(unix_seconds).unwrap()
    }

    fn debug(prefix: &str) -> Result<InstanceNaming, InvalidInstancePrefix> {
        InstanceNaming::resolve(Some(prefix), BuildKind::Debug)
    }

    // InstanceNamingTests

    #[test]
    fn a_task_is_never_taken_for_a_runner() {
        let tasks = InstanceNaming::tasks();
        assert_eq!(tasks.prefix(), "kinhintask-");
        assert!(tasks.is_ours("kinhintask-1") && !tasks.is_ours("kinhin-1"));
        assert!(!InstanceNaming::default().is_ours("kinhintask-1"));
    }

    #[test]
    fn a_vm_for_a_bake_is_never_taken_for_a_runner() {
        let id = InstanceNaming::bakes().mint(Timestamp::from_unix_seconds(1_760_000_000.0).unwrap(), 1);
        assert_eq!(id.as_str(), "kinhin-prepare-tmp-1760000000-00000001");
        assert!(InstanceNaming::bakes().is_ours(id.as_str()));
        assert!(!InstanceNaming::default().is_generated(id.as_str()));
    }

    #[test]
    fn no_override_means_the_fleet_prefix() {
        assert_eq!(
            InstanceNaming::resolve(None, BuildKind::Debug).unwrap().prefix(),
            "kinhin-"
        );
        assert_eq!(debug("").unwrap().prefix(), "kinhin-");
    }

    #[test]
    fn a_debug_override_replaces_the_prefix_and_a_release_build_ignores_it() {
        assert_eq!(debug("ke2e-").unwrap().prefix(), "ke2e-");
        for prefix in ["ke2e-", "Not Valid"] {
            assert_eq!(
                InstanceNaming::resolve(Some(prefix), BuildKind::Release),
                Ok(InstanceNaming::default())
            );
        }
    }

    #[test]
    fn an_unusable_override_is_an_error_not_a_fallback() {
        assert!(debug(&format!("{}-", "a".repeat(16))).is_ok());
        for bad in [
            "ke2e",
            "k-",
            "-",
            "2ke-",
            "Ke2e-",
            "k_e-",
            "ke2e-\n",
            "ke--",
            &format!("{}-", "a".repeat(17)),
        ] {
            assert_eq!(debug(bad), Err(InvalidInstancePrefix(bad.to_owned())), "{bad:?}");
        }
        assert_eq!(
            debug("X").unwrap_err().to_string(),
            "KINHIN_INSTANCE_PREFIX must be 2-16 lowercase letters or digits ending in '-', got 'X'"
        );
    }

    #[test]
    fn tests_run_in_a_debug_build_only_with_debug_assertions() {
        assert_eq!(BuildKind::CURRENT == BuildKind::Debug, cfg!(debug_assertions));
    }

    #[test]
    fn the_default_prefix_owns_current_and_legacy_names() {
        let naming = InstanceNaming::default();
        assert!(naming.is_ours("kinhin-1760000000-abcd1234"));
        assert!(naming.is_ours("orchard-1760000000-abcd1234"));
        assert!(!naming.is_ours("ke2e-1760000000-abcd1234"));
        assert!(!naming.is_ours("my-own-vm"));
    }

    #[test]
    fn an_overridden_prefix_owns_only_its_own_names() {
        let naming = debug("ke2e-").unwrap();
        assert!(naming.is_ours("ke2e-1760000000-abcd1234"));
        assert!(!naming.is_ours("kinhin-1760000000-abcd1234"));
        assert!(!naming.is_ours("orchard-1760000000-abcd1234"));
    }

    #[test]
    fn minted_names_carry_the_prefix_the_second_and_the_entropy() {
        let naming = InstanceNaming::default();
        let id = naming.mint(at(1_760_000_000.9), 0xab);
        assert_eq!(id.as_str(), "kinhin-1760000000-000000ab");
        assert!(naming.is_generated(id.as_str()));
        assert_eq!(naming.mint(at(-0.5), 0).as_str(), "kinhin-0-00000000");
    }

    // InstanceNamingTests.testGeneratedPatternRejectsAHandNamedInstance and
    // WatchdogTests.testGeneratedNamesAreTheOnlyOrphanCandidates
    #[test]
    fn only_generated_names_match_the_generated_shape() {
        let naming = InstanceNaming::default();
        assert!(naming.is_generated("kinhin-1717000000-a1b2"));
        for other in [
            "kinhin-foo",
            "kinhin-ci-linux",
            "kinhin-prepare-tmp-1760000000",
            "orchard-1717000000-a1b2",
            "macos-base",
            "kinhin-17170000-a1b2",
            "kinhin-171700000x-a1b2",
            "kinhin-1717000000-a1b",
            "kinhin-1717000000-A1B2",
            "kinhin-1717000000-a1b2\n",
        ] {
            assert!(!naming.is_generated(other), "{other:?}");
        }
    }

    // VMNamingTests and TrailingNewlineValidatorTests.testInstanceID

    #[test]
    fn foreign_and_unsafe_names_are_not_ids() {
        let naming = InstanceNaming::default();
        for bad in [
            "",
            "kinhin-",
            "runner-1",
            "../kinhin-1",
            "kinhin-../x",
            "kinhin-a..b",
            "kinhin-1/2",
            "kinhin-1 2",
            "kinhin-1;id",
            "tahoe-base",
            "kinhin-é",
            "kinhin-123-abc\n",
            "kinhin-123-abc\r\n",
            "kinhin-123-abc\r",
            "kinhin-123-abc\u{2028}",
        ] {
            assert_eq!(
                naming.instance_id(bad),
                Err(InvalidInstanceId(bad.to_owned())),
                "{bad:?}"
            );
            assert!(naming.existing_instance_id(bad).is_err(), "{bad:?}");
        }
        assert_eq!(
            naming.instance_id("x").unwrap_err().to_string(),
            "'x' is not a VM managed by kinhin"
        );
    }

    #[test]
    fn a_legacy_name_is_an_id_only_for_an_instance_that_exists() {
        let naming = InstanceNaming::default();
        let name = "orchard-1717000000-a1b2";
        assert!(naming.instance_id(name).is_err());
        assert_eq!(naming.existing_instance_id(name).unwrap().to_string(), name);
        assert!(naming.existing_instance_id("orchard-").is_err());
    }

    proptest! {
        #[test]
        fn every_minted_name_is_a_valid_id(seconds in 0_u32.., entropy: u32) {
            let naming = InstanceNaming::default();
            let id = naming.mint(at(f64::from(seconds)), entropy);
            prop_assert_eq!(naming.instance_id(id.as_str()), Ok(id));
        }

        #[test]
        fn an_accepted_name_is_one_safe_path_segment(name in "(kinhin-|orchard-)?[ -~]{0,12}") {
            if let Ok(id) = InstanceNaming::default().existing_instance_id(&name) {
                prop_assert_eq!(id.as_str(), &name);
                prop_assert!(!name.contains(['/', ' ', ';', '$', '\'']) && !name.contains(".."));
            }
        }
    }
}
