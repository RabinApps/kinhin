//! What healing asks for in the scenarios: the repairs of the machine, and a model.

use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Mutex, MutexGuard, PoisonError};

use async_trait::async_trait;
use kinhin_domain::Timestamp;
use kinhin_fleet::healing::{Advice, AdviceRequest, Advisor, Repairs, Setback, Signal, SignalKind};
use tokio::sync::Notify;
use tokio_util::sync::CancellationToken;

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// A machine whose agent for host jobs can be missing.
#[derive(Default)]
pub struct TestRepairs {
    pub lacks_agent: AtomicBool,
    pub checks: AtomicUsize,
    /// The next check panics.
    pub panics: AtomicBool,
    /// A check never ends while this is set.
    pub is_stuck: AtomicBool,
    /// The next check that finds something says so only after [`late`](Self::late).
    pub is_late: AtomicBool,
    pub late: Notify,
    pub installs: AtomicUsize,
    /// Why the next installation fails.
    pub problem: Mutex<Option<&'static str>>,
    /// An installation never ends while this is set.
    pub is_held: AtomicBool,
    pub prunes: AtomicUsize,
    /// So nothing may be pruned.
    pub is_pulling: AtomicBool,
}

#[async_trait]
impl Repairs for TestRepairs {
    async fn setup_problems(&self) -> Vec<Signal> {
        self.checks.fetch_add(1, Ordering::SeqCst);
        assert!(!self.panics.swap(false, Ordering::SeqCst), "the check panics");
        if self.is_stuck.load(Ordering::SeqCst) {
            std::future::pending::<()>().await;
        }
        if !self.lacks_agent.load(Ordering::SeqCst) {
            return Vec::new();
        }
        let mut signal = Signal::new(SignalKind::SetupCheck, "no agent").about("host-agent");
        signal.setup_action = Some("install_host_agent".to_owned());
        if self.is_late.swap(false, Ordering::SeqCst) {
            self.late.notified().await;
        }
        vec![signal]
    }

    async fn install_host_agent(&self) -> Result<String, String> {
        self.installs.fetch_add(1, Ordering::SeqCst);
        if self.is_held.load(Ordering::SeqCst) {
            std::future::pending::<()>().await;
        }
        if let Some(problem) = lock(&self.problem).take() {
            assert!(problem != "panic", "the installer panics");
            return Err(problem.to_owned());
        }
        self.lacks_agent.store(false, Ordering::SeqCst);
        Ok("installed gitea-runner 1.0".to_owned())
    }

    async fn prune_pulled_images(&self, _now: Timestamp, _run: &CancellationToken) -> Result<String, Setback> {
        self.prunes.fetch_add(1, Ordering::SeqCst);
        if self.is_pulling.load(Ordering::SeqCst) {
            return Err(Setback::Deferred("a pull is under way".to_owned()));
        }
        Ok("pruned Tart's OCI cache".to_owned())
    }

    async fn prune_toolchain_cache(&self, _now: Timestamp, _run: &CancellationToken) -> Result<String, Setback> {
        Ok("pruned the toolchain cache".to_owned())
    }
}

/// A model that says what it is told to.
pub struct TestAdvisor {
    pub is_ready: AtomicBool,
    pub answer: Mutex<Result<Advice, String>>,
    pub requests: Mutex<Vec<AdviceRequest>>,
    /// It never answers while this is set.
    pub is_held: AtomicBool,
}

impl Default for TestAdvisor {
    fn default() -> Self {
        Self {
            is_ready: AtomicBool::new(true),
            answer: Mutex::new(Err("the model is confused".to_owned())),
            requests: Mutex::default(),
            is_held: AtomicBool::default(),
        }
    }
}

impl TestAdvisor {
    /// It chooses `pick` from now on, and is sure.
    pub fn choose(&self, pick: &str, is_self_reported: bool) {
        *lock(&self.answer) = Ok(Advice {
            pick: Some(pick.to_owned()),
            is_confident: true,
            is_self_reported,
            explanation: "the forge\n\u{1b}flapped, token ghp_abcdefghijklmnopqrstuvwxyz0123456789".to_owned(),
            model: "small".to_owned(),
        });
    }

    pub fn requests(&self) -> Vec<AdviceRequest> {
        lock(&self.requests).clone()
    }
}

#[async_trait]
impl Advisor for TestAdvisor {
    fn name(&self) -> &'static str {
        "ollama:small"
    }

    async fn is_available(&self) -> bool {
        self.is_ready.load(Ordering::SeqCst)
    }

    async fn advise(&self, request: &AdviceRequest) -> Result<Advice, String> {
        lock(&self.requests).push(request.clone());
        if self.is_held.load(Ordering::SeqCst) {
            std::future::pending::<()>().await;
        }
        lock(&self.answer).clone()
    }
}
