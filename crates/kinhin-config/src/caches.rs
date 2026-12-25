//! The caches on the host, and how many project images are kept.

use crate::error::Result;
use crate::value::at_least;
use crate::written;

/// `toolchain_cache:`: when downloads of toolchains are deleted.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ToolchainCache {
    /// `auto_prune`: the daemon deletes old downloads every day.
    pub auto_prune: bool,
    /// `max_age_days`: days a download is kept unused. 0 is no limit.
    pub max_age_days: i64,
    /// `max_gb`: the size in GB beyond which the longest unused ones go. 0 is no limit.
    pub max_gb: i64,
}

impl Default for ToolchainCache {
    fn default() -> Self {
        Self {
            auto_prune: true,
            max_age_days: 30,
            max_gb: 50,
        }
    }
}

/// `tart_cache:`: the bounds on what Tart has pulled. 0 is no limit, which is the default.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct TartCache {
    /// `max_gb`: its size in GB.
    pub max_gb: i64,
    /// `max_age_days`: days an image is kept unused.
    pub max_age_days: i64,
}

impl TartCache {
    /// Whether there is any limit. Without one nothing is ever removed.
    #[must_use]
    pub const fn is_bounded(&self) -> bool {
        self.max_gb > 0 || self.max_age_days > 0
    }
}

const NO_SIZE_LIMIT: &str = " (0 = no size limit)";
const NO_AGE_LIMIT: &str = " (0 = no age limit)";

pub(crate) fn read_toolchain_cache(written: Option<&written::CachePolicy>) -> Result<ToolchainCache> {
    let default = ToolchainCache::default();
    let Some(written) = written else { return Ok(default) };
    let has_bounds = written.max_age_days.is_some() || written.max_gb.is_some();
    if written.auto_prune == Some(false) && !has_bounds {
        invalid!(
            "toolchain_cache: set auto_prune: false together with explicit max_age_days / max_gb values, or remove the \
             section (the defaults are auto_prune: true, 30 days, 50 GB)"
        );
    }
    let max_age_days = at_least(written.max_age_days, 0, "toolchain_cache.max_age_days", NO_AGE_LIMIT)?;
    let max_gb = at_least(written.max_gb, 0, "toolchain_cache.max_gb", NO_SIZE_LIMIT)?;
    Ok(ToolchainCache {
        auto_prune: written.auto_prune.unwrap_or(default.auto_prune),
        max_age_days: max_age_days.unwrap_or(default.max_age_days),
        max_gb: max_gb.unwrap_or(default.max_gb),
    })
}

pub(crate) fn read_tart_cache(written: Option<&written::TartCache>) -> Result<TartCache> {
    let Some(written) = written else {
        return Ok(TartCache::default());
    };
    Ok(TartCache {
        max_gb: at_least(written.max_gb, 0, "tart_cache.max_gb", NO_SIZE_LIMIT)?.unwrap_or(0),
        max_age_days: at_least(written.max_age_days, 0, "tart_cache.max_age_days", NO_AGE_LIMIT)?.unwrap_or(0),
    })
}
