//! What a system brings to a runner, made up: scripts instead of a sandbox, and a disk that is a folder.

use std::io;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_outside::Error;
use kinhin_outside::layout::Layout;
use kinhin_outside::process_table::ProcessIdentity;
use kinhin_outside::unix::cage::{Cage, Contents, Disks, Launch, Reaper};
use kinhin_outside::unix::processes::children;
use kinhin_outside::unix::sockets::Listener;

/// Plays Java: it reads its secret, prints it, and waits for its end or for `finish`. With `over` it logs the end of a step
/// and goes on, as the real one does.
pub(crate) const JAVA: &str = r#"
root='@ROOT@'
trap "echo bye; exit 0" TERM
IFS= read -r secret < "$root/control/arguments"
printf "read %s\nand no end" "$secret"
: > "$root/ready"
while [ -d "$root" ] && [ ! -e "$root/finish" ]; do
    if [ -e "$root/over" ]; then
        rm "$root/over" "$root/ready"
        printf "\n[2026-12-24 21:28:34,844] Finished executing step. StepId{stepUuid={2}}\n"
    fi
    sleep 0.02
done
exit 3
"#;

/// [`JAVA`] as the program that is started.
pub(crate) fn launcher(layout: &Layout) -> String {
    format!("#!/bin/sh{}", JAVA.replace("@ROOT@", layout.root()))
}

/// As bubblewrap does it: its first child is the sandbox and plays Java.
pub(crate) fn wrapper(layout: &Layout) -> String {
    format!("#!/bin/sh\n({}) &\nwait $!\n", JAVA.replace("@ROOT@", layout.root()))
}

/// A sandbox whose first process is a child of the program that was started.
pub(crate) struct Nested {
    pub(crate) program: String,
    /// Whether nobody could end it.
    pub(crate) is_lost: bool,
}

#[async_trait]
impl Cage for Nested {
    fn prepare(&self, _layout: &Layout) -> Result<(), Error> {
        Ok(())
    }

    fn listen(&self, layout: &Layout) -> io::Result<(Listener, u16)> {
        Listener::own(&layout.relay_socket()).map(|listener| (listener, 3128))
    }

    fn launch(&self, _contents: Contents<'_>) -> Result<Launch, Error> {
        Ok(Launch {
            program: self.program.clone(),
            arguments: Vec::new(),
            environment: Vec::new(),
            leads_group: false,
        })
    }

    async fn hold(
        &self,
        _layout: &Layout,
        launcher: &ProcessIdentity,
        _log: &str,
    ) -> Result<Option<ProcessIdentity>, Error> {
        if self.is_lost {
            return Err(Error::Step("nobody could end it".to_owned()));
        }
        loop {
            if let Some(first) = children(launcher).first() {
                return Ok(Some(*first));
            }
            tokio::time::sleep(Duration::from_millis(10)).await;
        }
    }
}

/// Ends nothing, and counts how often it was asked to.
#[derive(Default)]
pub(crate) struct Runs {
    pub(crate) ends: AtomicU32,
    /// Something is left from this end on; never with 0.
    pub(crate) fails_from: AtomicU32,
    pub(crate) lacks: Mutex<Option<String>>,
}

#[async_trait]
impl Reaper for Runs {
    async fn missing(&self) -> Option<String> {
        self.lacks.lock().unwrap().clone()
    }

    async fn end(&self, _layout: &Layout) -> Result<(), Error> {
        let end = self.ends.fetch_add(1, Ordering::SeqCst) + 1;
        match self.fails_from.load(Ordering::SeqCst) {
            from if from > 0 && end >= from => Err(Error::Step("a process stays".to_owned())),
            _ => Ok(()),
        }
    }
}

/// Nothing is mounted: the disk is the folder where one would be.
#[derive(Default)]
pub(crate) struct Disk {
    pub(crate) is_mounted: AtomicBool,
    /// `create` or `remove`.
    pub(crate) fails: Mutex<Option<&'static str>>,
}

impl Disk {
    fn try_to(&self, what: &'static str) -> Result<(), Error> {
        if *self.fails.lock().unwrap() == Some(what) {
            return Err(Error::Step(format!("the disk does not {what}")));
        }
        Ok(())
    }

    pub(crate) fn is_mounted(&self) -> bool {
        self.is_mounted.load(Ordering::SeqCst)
    }
}

#[async_trait]
impl Disks for Disk {
    async fn create(&self, layout: &Layout, _limit: u64) -> Result<(), Error> {
        self.try_to("create")?;
        self.remove(layout).await?;
        std::fs::create_dir(layout.volume())?;
        self.is_mounted.store(true, Ordering::SeqCst);
        Ok(())
    }

    async fn remove(&self, layout: &Layout) -> Result<(), Error> {
        self.try_to("remove")?;
        // There is none the first time.
        let _ = std::fs::remove_dir_all(layout.volume());
        self.is_mounted.store(false, Ordering::SeqCst);
        Ok(())
    }

    fn left(&self, _layout: &Layout) -> io::Result<Option<u64>> {
        Ok(self.is_mounted().then_some(1 << 40))
    }
}
