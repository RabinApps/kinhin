//! `eta:`: estimates of how long queued and running jobs take.

use crate::error::Result;
use crate::value::within;
use crate::written;

/// `eta:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Eta {
    /// `eta.enabled`: finished jobs are recorded and estimates are made.
    pub enabled: bool,
    /// `eta.lookback_days`: how old a job may be to count.
    pub lookback_days: i64,
    /// `eta.max_samples`: the most jobs that count for one estimate.
    pub max_samples: i64,
    /// `eta.min_samples`: the fewest jobs an estimate is made from.
    pub min_samples: i64,
}

impl Default for Eta {
    fn default() -> Self {
        Self {
            enabled: false,
            lookback_days: 30,
            max_samples: 2000,
            min_samples: 20,
        }
    }
}

pub(crate) fn read(written: Option<&written::Eta>) -> Result<Eta> {
    let default = Eta::default();
    let Some(written) = written else { return Ok(default) };
    let lookback_days = within(written.lookback_days, &(1..=365), "eta.lookback_days", "")?;
    let max_samples = within(written.max_samples, &(10..=10_000), "eta.max_samples", "")?;
    let min_samples = within(written.min_samples, &(1..=500), "eta.min_samples", "")?;
    let max_samples = max_samples.unwrap_or(default.max_samples);
    let min_samples = min_samples.unwrap_or(default.min_samples);
    if max_samples < min_samples {
        invalid!("eta.max_samples ({max_samples}) must be >= eta.min_samples ({min_samples})");
    }
    Ok(Eta {
        enabled: written.enabled.unwrap_or(default.enabled),
        lookback_days: lookback_days.unwrap_or(default.lookback_days),
        max_samples,
        min_samples,
    })
}
