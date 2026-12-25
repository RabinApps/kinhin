//! Which system the VMs run, which decides whether several strict runners share one. `refreshGuestKinds` in
//! `FleetEngine+Isolation.swift`.

use kinhin_domain::{HostOs, RuntimeId};

use crate::fleet::Fleet;
use crate::lock::lock;

impl Fleet {
    /// The system in the VMs, once it is known.
    pub(crate) fn guest(&self) -> Option<HostOs> {
        *lock(&self.guest)
    }

    /// How many runners a new instance on `runtime` gets.
    pub(crate) fn runners_on(&self, runtime: RuntimeId) -> i64 {
        self.parts.settings.density.on(runtime, self.guest())
    }

    /// Asks which system the image has, if that matters. In each pass: another one can take its name.
    pub(crate) async fn look_at_guest(&self) {
        let settings = &self.parts.settings;
        let Some((image, vms)) = settings.density.vm_image().zip(self.parts.tart.as_ref()) else {
            return;
        };
        let guest = vms.guest_os(image).await;
        let before = std::mem::replace(&mut *lock(&self.guest), guest);
        if before == guest {
            return;
        }
        let capacity = settings.job_capacity(guest);
        self.board.change(|status| status.job_capacity = capacity);
        if guest == Some(HostOs::Linux) {
            let text = format!("{image} is a Linux image: strict keeps one runner in each of its VMs");
            self.warn("engine", &text);
        }
    }
}
