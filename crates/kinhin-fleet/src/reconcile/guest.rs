//! Which system the VMs run, which decides whether several strict runners share one. `refreshGuestKinds` in
//! `FleetEngine+Isolation.swift`.

use std::collections::BTreeSet;

use kinhin_domain::{HostOs, RuntimeId, VmRecord};

use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::lock::lock;
use crate::settings::Systems;

impl Fleet {
    /// The system in the VMs of each image, as far as it is known.
    pub(crate) fn systems(&self) -> Systems {
        lock(&self.systems).clone()
    }

    /// How many runners a new instance on `runtime` gets, for a VM one of the default image.
    pub(crate) fn runners_on(&self, runtime: RuntimeId) -> i64 {
        let settings = &self.parts.settings;
        let guest = self.systems().of(&settings.pools.of(runtime, None).image);
        settings.density.on(runtime, guest)
    }

    /// How many runners an instance like that of `record` gets.
    pub(crate) fn runners_like(&self, record: &VmRecord) -> i64 {
        let settings = &self.parts.settings;
        let guest = self.systems().of(&settings.pool_of(record).image);
        settings.density.on(runtime_of(record), guest)
    }

    /// Asks which system the images have, if that matters. In each pass: another one can take the name.
    pub(crate) async fn look_at_guests(&self) {
        let settings = &self.parts.settings;
        let Some(vms) = self.parts.tart.as_ref() else {
            return;
        };
        let before = self.systems();
        let mut systems = before.clone();
        // What runs in it also decides whether Bitbucket's runner, which stays outside, fits the image.
        let has_outside = settings.outside_runtimes().contains(&RuntimeId::Tart);
        let vms_of = settings.pools.on(RuntimeId::Tart).filter(|_| has_outside);
        let shared = settings.density.vm_images().iter();
        let images: BTreeSet<_> = shared.chain(vms_of.map(|pool| &pool.image)).collect();
        for image in images {
            let system = vms.guest_os(image).await;
            if system == Some(HostOs::Linux) && before.of(image) != system {
                let text = format!("{image} is a Linux image: strict keeps one runner in each of its VMs");
                self.warn("engine", &text);
            }
            systems.set(image, system);
        }
        if systems == before {
            return;
        }
        let capacity = settings.job_capacity(&systems);
        *lock(&self.systems) = systems;
        self.board.change(|status| status.job_capacity = capacity);
    }
}
