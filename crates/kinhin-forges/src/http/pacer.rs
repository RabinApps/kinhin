//! Waiting between attempts.

use std::time::Duration;

use async_trait::async_trait;

/// How the retry loop waits. Tests record the waits instead.
#[async_trait]
pub trait Pacer: Send + Sync {
    /// Waits.
    async fn pause(&self, duration: Duration);

    /// A random number from 0 up to 1, which spreads the retries of many clients.
    fn jitter(&self) -> f64;
}

/// Waits on the clock of the async runtime.
#[derive(Clone, Copy, Debug, Default)]
pub struct SystemPacer;

#[async_trait]
impl Pacer for SystemPacer {
    async fn pause(&self, duration: Duration) {
        tokio::time::sleep(duration).await;
    }

    fn jitter(&self) -> f64 {
        // Without randomness the retries are only not spread.
        f64::from(getrandom::u32().unwrap_or_default()) / (f64::from(u32::MAX) + 1.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test(start_paused = true)]
    async fn a_pause_takes_as_long_as_asked() {
        let start = tokio::time::Instant::now();
        SystemPacer.pause(Duration::from_secs(7)).await;
        assert_eq!(start.elapsed(), Duration::from_secs(7));
    }

    #[test]
    fn jitter_varies_between_0_and_1() {
        let jitters: Vec<_> = (0..64).map(|_| SystemPacer.jitter()).collect();
        assert!(jitters.iter().all(|jitter| (0.0..1.0).contains(jitter)), "{jitters:?}");
        assert!(jitters.iter().any(|jitter| *jitter < 0.5) && jitters.iter().any(|jitter| *jitter >= 0.5));
    }
}
