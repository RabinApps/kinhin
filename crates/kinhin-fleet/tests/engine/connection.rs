//! What the engine does with a forge that hands out its jobs over a connection.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, PoisonError};

use async_trait::async_trait;
use kinhin_domain::{ForgeError, ForgeListener, JitForge, ListenerForge, RuntimeId, Secret};
use kinhin_testkit::control::FakeError;
use tokio::sync::Notify;

type Wake = Arc<dyn Fn() + Send + Sync>;

/// Its connection, and the runners it makes.
pub struct ScaleSet {
    connection: Arc<Connection>,
}

struct Connection {
    name: String,
    /// What was done with every connection that shares this list.
    log: Mutex<Arc<Mutex<Vec<String>>>>,
    is_held: AtomicBool,
    makes_none: AtomicBool,
    reached: Notify,
    slots: Mutex<Option<BTreeMap<RuntimeId, usize>>>,
    wake: Mutex<Option<Wake>>,
}

fn take<T: Clone>(mutex: &Mutex<T>) -> T {
    mutex.lock().unwrap_or_else(PoisonError::into_inner).clone()
}

impl ScaleSet {
    pub fn new(name: &str) -> Self {
        Self {
            connection: Arc::new(Connection {
                name: name.to_owned(),
                log: Mutex::default(),
                is_held: AtomicBool::new(false),
                makes_none: AtomicBool::new(false),
                reached: Notify::new(),
                slots: Mutex::default(),
                wake: Mutex::default(),
            }),
        }
    }

    /// Writes into the same list as `other`.
    pub fn share_log(&self, other: &Self) {
        *self.connection.log.lock().unwrap() = take(&other.connection.log);
    }

    pub fn log(&self) -> Vec<String> {
        let log = take(&self.connection.log);
        take(&*log)
    }

    /// How many jobs the fleet has room for: in Docker, and on the machine itself.
    pub fn room(&self) -> [Option<usize>; 2] {
        let slots = take(&self.connection.slots).unwrap_or_default();
        [RuntimeId::Docker, RuntimeId::Host].map(|runtime| slots.get(&runtime).copied())
    }

    /// Its jobs changed.
    pub fn wake(&self) {
        if let Some(wake) = take(&self.connection.wake) {
            wake();
        }
    }

    /// The next connection does not come about.
    pub fn hold(&self) {
        self.connection.is_held.store(true, Ordering::SeqCst);
    }

    /// The next runner is not made.
    pub fn refuse_runner(&self) {
        self.connection.makes_none.store(true, Ordering::SeqCst);
    }

    /// Waits until the engine tries that.
    pub async fn reached(&self) {
        self.connection.reached.notified().await;
    }
}

impl Connection {
    fn note(&self, what: &str) {
        let log = take(&self.log);
        log.lock().unwrap().push(format!("{what} {}", self.name));
    }
}

#[async_trait]
impl ForgeListener for Connection {
    async fn start(&self) {
        self.note("start");
        if self.is_held.load(Ordering::SeqCst) {
            self.reached.notify_one();
            std::future::pending::<()>().await;
        }
    }

    async fn stop(&self) {
        self.note("stop");
    }
}

impl ListenerForge for ScaleSet {
    fn listeners(&self) -> Vec<Arc<dyn ForgeListener>> {
        let listener: Arc<dyn ForgeListener> = Arc::<Connection>::clone(&self.connection);
        vec![listener]
    }

    fn offer(&self, slots: &BTreeMap<RuntimeId, usize>, _closed: &BTreeSet<String>) {
        *self.connection.slots.lock().unwrap() = Some(slots.clone());
    }

    fn notify(&self, wake: Wake) {
        *self.connection.wake.lock().unwrap() = Some(wake);
    }
}

#[async_trait]
impl JitForge for ScaleSet {
    async fn jit_runner_config(&self, name: &str, labels: &[String]) -> Result<Option<Secret<String>>, ForgeError> {
        self.connection.note("runner for");
        if self.connection.makes_none.swap(false, Ordering::SeqCst) {
            return Err(FakeError::new("no runner").into());
        }
        Ok(Some(Secret::new(format!("jit-{name}-{}", labels.join("+")))))
    }
}
