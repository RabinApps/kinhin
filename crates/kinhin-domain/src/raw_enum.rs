//! Enums whose cases have a fixed text form, as Swift's `enum X: String` does.

/// Declares an enum with its raw values: the text used in config, on the wire and on disk.
macro_rules! raw_enum {
    ($(#[$meta:meta])* pub enum $name:ident { $($(#[$case_meta:meta])* $case:ident = $raw:literal,)+ }) => {
        $(#[$meta])*
        #[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, serde::Serialize, serde::Deserialize)]
        pub enum $name {
            $($(#[$case_meta])* #[serde(rename = $raw)] $case,)+
        }

        impl $name {
            /// Every case, in declaration order.
            pub const ALL: &'static [Self] = &[$(Self::$case),+];

            /// The raw value.
            #[must_use]
            pub const fn as_str(self) -> &'static str {
                match self { $(Self::$case => $raw,)+ }
            }

            /// The case with this raw value, or `None` for any other text.
            #[must_use]
            pub fn from_raw(raw: &str) -> Option<Self> {
                Self::ALL.iter().copied().find(|case| case.as_str() == raw)
            }
        }
    };
}

#[cfg(test)]
mod tests {
    use crate::{
        CacheAccess, ForgeId, IsolationMode, JobOrigin, JobResult, LinuxPlatform, PipelineGranularity,
        PipelineLogScope, PipelineStepState, RuntimeId, VmPhase,
    };

    macro_rules! assert_raw_values {
        ($type:ident, $($raw:literal),+) => {
            let expected = [$($raw),+];
            assert_eq!($type::ALL.iter().map(|case| case.as_str()).collect::<Vec<_>>(), expected);
            for (case, raw) in $type::ALL.iter().zip(expected) {
                assert_eq!($type::from_raw(raw), Some(*case));
                let json = format!("\"{raw}\"");
                assert_eq!(serde_json::to_string(case).unwrap(), json);
                assert_eq!(serde_json::from_str::<$type>(&json).unwrap(), *case);
            }
            assert_eq!($type::from_raw("Nonsense"), None);
            assert!(serde_json::from_str::<$type>("\"Nonsense\"").is_err());
        };
    }

    #[test]
    fn raw_values_match_swift() {
        assert_raw_values!(RuntimeId, "tart", "appleContainer", "docker", "hyperV", "host");
        assert_raw_values!(
            ForgeId,
            "github",
            "gitlab",
            "gitea",
            "forgejo",
            "buildkite",
            "azuredevops",
            "bitbucket",
            "kinhin-relay"
        );
        assert_raw_values!(
            VmPhase,
            "cloning",
            "booting",
            "registering",
            "warm",
            "ready",
            "busy",
            "deleting",
            "failed"
        );
        assert_raw_values!(IsolationMode, "strict", "shared", "none");
        assert_raw_values!(JobOrigin, "trusted", "fork", "unknown");
        assert_raw_values!(CacheAccess, "off", "seeded", "writable");
        assert_raw_values!(LinuxPlatform, "linux/arm64", "linux/amd64");
        assert_raw_values!(
            PipelineStepState,
            "pending",
            "running",
            "succeeded",
            "failed",
            "skipped",
            "cancelled"
        );
        assert_raw_values!(PipelineGranularity, "step", "job");
        assert_raw_values!(PipelineLogScope, "step", "job");
        assert_raw_values!(JobResult, "success", "failure", "cancellation", "timeout", "skip");
    }
}
