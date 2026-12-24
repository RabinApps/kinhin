//! Answers to ask about again. Ported from `ConditionalGetCache.swift`.
//!
//! A poll asks "has this changed?" (`If-None-Match`) instead of reading everything again. GitHub does not count the
//! answer "no" (304) against the budget, and that is nearly every answer to an idle fleet.

use std::collections::HashMap;
use std::sync::{Arc, Mutex, PoisonError};

use reqwest::header::HeaderValue;

/// How many answers are kept.
const CAPACITY: usize = 256;
/// How many bytes they have together: a few large lists must not hold on to megabytes.
const BYTE_CAPACITY: usize = 8 << 20;

/// An answer that was read before.
#[derive(Clone)]
pub(crate) struct Known {
    /// Names this version of the answer.
    pub(crate) etag: HeaderValue,
    pub(crate) body: Arc<[u8]>,
}

/// The answers by address. The addresses come and go with every workflow run, so the one that was not used for the
/// longest time makes room.
pub(crate) struct ConditionalCache {
    capacity: usize,
    byte_capacity: usize,
    /// A leaf lock.
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    entries: HashMap<String, (Known, u64)>,
    /// Counts the uses.
    uses: u64,
    bytes: usize,
}

impl Default for ConditionalCache {
    fn default() -> Self {
        Self::new(CAPACITY, BYTE_CAPACITY)
    }
}

impl ConditionalCache {
    fn new(capacity: usize, byte_capacity: usize) -> Self {
        Self {
            capacity,
            byte_capacity,
            state: Mutex::default(),
        }
    }

    /// What was read at `address` before.
    pub(crate) fn get(&self, address: &str) -> Option<Known> {
        let mut state = self.state.lock().unwrap_or_else(PoisonError::into_inner);
        state.uses += 1;
        let now = state.uses;
        let (known, used) = state.entries.get_mut(address)?;
        *used = now;
        Some(known.clone())
    }

    /// Keeps an answer. One that is larger than the whole cache is not kept.
    pub(crate) fn store(&self, address: &str, etag: HeaderValue, body: &[u8]) {
        let mut state = self.state.lock().unwrap_or_else(PoisonError::into_inner);
        state.uses += 1;
        let entry = (
            Known {
                etag,
                body: body.into(),
            },
            state.uses,
        );
        state.bytes += body.len();
        if let Some((previous, _)) = state.entries.insert(address.to_owned(), entry) {
            state.bytes -= previous.body.len();
        }
        while state.entries.len() > self.capacity || state.bytes > self.byte_capacity {
            let oldest = state.entries.iter().min_by_key(|(_, (_, used))| *used);
            let oldest = oldest.map(|(address, _)| address.clone()).unwrap_or_default();
            let removed = state.entries.remove(&oldest);
            state.bytes -= removed.map_or(0, |(known, _)| known.body.len());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn store(cache: &ConditionalCache, address: &str, etag: &'static str, body: &str) {
        cache.store(address, HeaderValue::from_static(etag), body.as_bytes());
    }

    /// `etag body`
    fn known(cache: &ConditionalCache, address: &str) -> Option<String> {
        let known = cache.get(address)?;
        let body = String::from_utf8_lossy(&known.body).into_owned();
        Some(format!("{} {body}", known.etag.to_str().unwrap()))
    }

    // ConditionalGetCacheTests
    #[test]
    fn the_last_answer_is_kept_until_others_need_the_room() {
        let cache = ConditionalCache::new(2, 100);
        assert_eq!(known(&cache, "a"), None);
        store(&cache, "a", "1", "one");
        store(&cache, "a", "2", "two");
        store(&cache, "b", "1", "b");
        assert_eq!(known(&cache, "a").as_deref(), Some("2 two"));
        store(&cache, "c", "1", "c");
        assert_eq!(known(&cache, "b"), None, "`a` was used after `b`");
        assert!(known(&cache, "a").is_some() && known(&cache, "c").is_some());
    }

    // ConditionalGetCacheTests, the bytes
    #[test]
    fn all_answers_together_stay_below_the_limit() {
        let cache = ConditionalCache::new(100, 10);
        store(&cache, "a", "1", "12345");
        store(&cache, "a", "1", "123456");
        store(&cache, "b", "1", "1234");
        assert!(known(&cache, "a").is_some() && known(&cache, "b").is_some());
        store(&cache, "c", "1", "1");
        assert_eq!((known(&cache, "a"), known(&cache, "c")), (None, Some("1 1".to_owned())));
        store(&cache, "huge", "1", "12345678901");
        assert_eq!(known(&cache, "huge"), None);
        assert_eq!(
            cache.state.lock().unwrap().bytes,
            0,
            "it took the room of all others first, as in Swift"
        );
    }
}
