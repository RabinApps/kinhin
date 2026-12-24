//! The registration token that all runners of an account share for its short life. Ported from
//! `RegistrationTokenCache.swift`.

use std::time::Duration;

use kinhin_domain::{RegistrationToken, Secret, Timestamp};

use crate::Error;

/// How long a token is used whose expiry nobody told.
const UNKNOWN_LIFETIME: Duration = Duration::from_mins(50);
/// How long before its end a token is replaced: a runner still has to boot and register with it.
const MARGIN: Duration = Duration::from_mins(5);

/// The latest token. A new client starts with an empty cache, so no token outlives the access token it was made with.
#[derive(Default)]
pub(crate) struct RegistrationCache {
    /// Held while a token is made, so that runners that start together get the same one.
    latest: tokio::sync::Mutex<Option<Latest>>,
}

struct Latest {
    token: Secret<String>,
    /// In seconds since 1970.
    good_until: f64,
}

impl RegistrationCache {
    /// The token, from `mint` unless the latest one is still good at `now`. Without a date it is always made anew.
    pub(crate) async fn token(
        &self,
        now: Option<Timestamp>,
        mint: impl Future<Output = Result<RegistrationToken, Error>> + Send,
    ) -> Result<Secret<String>, Error> {
        let mut latest = self.latest.lock().await;
        let now = now.map_or(f64::INFINITY, Timestamp::unix_seconds);
        if let Some(latest) = latest.as_ref().filter(|latest| now < latest.good_until) {
            return Ok(latest.token.clone());
        }
        let RegistrationToken { token, expires_at } = mint.await?;
        let expires_at = expires_at.map_or(now + UNKNOWN_LIFETIME.as_secs_f64(), Timestamp::unix_seconds);
        *latest = Some(Latest {
            token: token.clone(),
            good_until: expires_at - MARGIN.as_secs_f64(),
        });
        Ok(token)
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::ForgeId;

    use super::*;

    fn at(minutes: f64) -> Timestamp {
        Timestamp::from_unix_seconds(1_798_115_445.0 + minutes * 60.0).unwrap()
    }

    async fn token(
        cache: &RegistrationCache,
        now: Option<Timestamp>,
        new: &str,
        expires_at: Option<Timestamp>,
    ) -> String {
        let token = RegistrationToken {
            token: Secret::new(new.to_owned()),
            expires_at,
        };
        let token = cache.token(now, async { Ok(token) }).await.unwrap();
        token.expose().clone()
    }

    // RegistrationTokenCacheTests
    #[tokio::test]
    async fn a_token_is_used_until_five_minutes_before_its_end() {
        let cache = RegistrationCache::default();
        for (now, new, expires_at, used) in [
            (Some(at(0.0)), "a", Some(at(60.0)), "a"),
            (Some(at(54.9)), "b", Some(at(60.0)), "a"),
            (Some(at(55.0)), "b", Some(at(59.0)), "b"),
            // One that is about to end is used once.
            (Some(at(55.0)), "c", None, "c"),
            (Some(at(99.9)), "d", None, "c"),
            (Some(at(100.0)), "d", None, "d"),
            (None, "e", Some(at(200.0)), "e"),
            (Some(at(101.0)), "f", Some(at(200.0)), "e"),
        ] {
            assert_eq!(token(&cache, now, new, expires_at).await, used, "{new}");
        }
    }

    #[tokio::test]
    async fn a_failure_is_not_kept() {
        let cache = RegistrationCache::default();
        let failure = Error::Unauthorized { forge: ForgeId::GitHub };
        cache.token(Some(at(0.0)), async { Err(failure) }).await.unwrap_err();
        assert_eq!(token(&cache, Some(at(0.0)), "a", None).await, "a");
    }
}
