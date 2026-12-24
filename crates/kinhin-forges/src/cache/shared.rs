//! One list for everything that reads the same address. Ported from `SharedListCache.swift`.

use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use kinhin_core::clock::Clock;

use crate::Error;

/// A list that is good for a short time, so that many readers cost one request.
///
/// Readers that come while the list is read wait for it. A failure is not kept: who waited then asks again.
pub(crate) struct SharedList<T> {
    ttl: Duration,
    /// Rises when the list became wrong. A list that was asked for before that is not used any more.
    generation: AtomicU64,
    /// Held while the list is read, which is why it is not a std one. Nothing is locked for long under it.
    latest: tokio::sync::Mutex<Option<Latest<T>>>,
}

struct Latest<T> {
    generation: u64,
    asked: Duration,
    list: Vec<T>,
}

impl<T: Clone + Send> SharedList<T> {
    pub(crate) fn new(ttl: Duration) -> Self {
        Self {
            ttl,
            generation: AtomicU64::new(0),
            latest: tokio::sync::Mutex::const_new(None),
        }
    }

    /// The list, from `fetch` unless there is one that is new enough.
    pub(crate) async fn get(
        &self,
        clock: &dyn Clock,
        fetch: impl Future<Output = Result<Vec<T>, Error>> + Send,
    ) -> Result<Vec<T>, Error> {
        let mut latest = self.latest.lock().await;
        let generation = self.generation.load(Ordering::Relaxed);
        let asked = clock.elapsed();
        if let Some(latest) = &*latest
            && latest.generation == generation
            && asked.saturating_sub(latest.asked) < self.ttl
        {
            return Ok(latest.list.clone());
        }
        let list = fetch.await?;
        *latest = Some(Latest {
            generation,
            asked,
            list: list.clone(),
        });
        Ok(list)
    }

    /// Has the next reader ask again, after something changed the list.
    pub(crate) fn invalidate(&self) {
        self.generation.fetch_add(1, Ordering::Relaxed);
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Mutex;
    use std::sync::atomic::AtomicUsize;
    use std::time::SystemTime;

    use kinhin_domain::ForgeId;

    use super::*;

    #[derive(Default)]
    struct Hands(Mutex<Duration>);

    impl Clock for Hands {
        fn wall(&self) -> SystemTime {
            SystemTime::UNIX_EPOCH + self.elapsed()
        }

        fn awake(&self) -> Duration {
            self.elapsed()
        }

        fn elapsed(&self) -> Duration {
            *self.0.lock().unwrap()
        }
    }

    #[derive(Default)]
    struct Source {
        clock: Hands,
        calls: AtomicUsize,
    }

    impl Source {
        fn at(&self, seconds: u64) {
            *self.clock.0.lock().unwrap() = Duration::from_secs(seconds);
        }

        /// The number of this call.
        async fn read(&self, shared: &SharedList<usize>) -> usize {
            let fetch = async {
                tokio::task::yield_now().await;
                Ok(vec![self.calls.fetch_add(1, Ordering::Relaxed)])
            };
            shared.get(&self.clock, fetch).await.unwrap()[0]
        }
    }

    // SharedListCacheTests
    #[tokio::test]
    async fn a_list_is_shared_while_it_is_new_and_right() {
        let (shared, source) = (SharedList::new(Duration::from_secs(3)), Source::default());
        assert_eq!(tokio::join!(source.read(&shared), source.read(&shared)), (0, 0));
        source.at(2);
        assert_eq!(source.read(&shared).await, 0);
        source.at(3);
        assert_eq!(source.read(&shared).await, 1);
        shared.invalidate();
        assert_eq!(source.read(&shared).await, 2);
        assert_eq!(source.clock.wall(), SystemTime::UNIX_EPOCH + source.clock.awake());
    }

    // SharedListCacheTests, a list that was asked for before it became wrong
    #[tokio::test]
    async fn a_list_that_became_wrong_on_its_way_is_not_kept() {
        let (shared, source) = (SharedList::new(Duration::from_secs(3)), Source::default());
        let (first, ()) = tokio::join!(source.read(&shared), async { shared.invalidate() });
        assert_eq!((first, source.read(&shared).await), (0, 1));
    }

    // SharedListCacheTests, a failure
    #[tokio::test]
    async fn a_failure_is_not_kept() {
        let (shared, source) = (SharedList::new(Duration::from_secs(3)), Source::default());
        let failure = Error::Unauthorized { forge: ForgeId::GitHub };
        shared.get(&source.clock, async { Err(failure) }).await.unwrap_err();
        assert_eq!(source.read(&shared).await, 0);
    }
}
