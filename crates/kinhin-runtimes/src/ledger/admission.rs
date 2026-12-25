//! Who may start an instance now. Ported from `InstanceSlots.swift`.
//!
//! The fleet and every task, in whichever process, are admitted here, one at a time while the ledger is locked, so no two
//! of them take the same slot. Nobody holds a slot while waiting for another and nobody waits while the ledger is locked,
//! so nothing can block for ever. Who comes first is served first: a waiter leaves a ticket, and a later caller is only
//! admitted if every earlier ticket still fits afterwards.

use std::collections::BTreeMap;

use kinhin_domain::{HostOs, Timestamp};
use serde::{Deserialize, Serialize};

use super::files::{Folder, Record, epoch_millis};
use super::{InstanceLedger, Lease, LedgerError};

/// How many macOS VMs may run at once: Apple's license and its Virtualization framework allow no more.
pub const MAC_OS_VM_LIMIT: usize = 2;

/// What the tickets of the fleet start with. Every other ticket is a task's and has the name of its instance.
pub const FLEET_TICKET_PREFIX: &str = "fleet-";

/// What the instances of tasks start with. Every other instance is the fleet's.
pub const TASK_INSTANCE_PREFIX: &str = "kinhintask-";

/// The limits that one instance is admitted under.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SlotLimits {
    /// How many instances this host holds at once: kinhin's, and any other running one of the runtime that is asked for.
    pub total: usize,
    /// Whether the new instance is a macOS VM.
    pub is_mac_os: bool,
    /// Set by the fleet, whose plan already keeps its own instances within `total`: the total then only counts while a task
    /// holds an instance or waits for one.
    pub total_only_with_tasks: bool,
}

/// An instance that is up or about to be.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Occupant {
    /// Its name.
    pub name: String,
    /// Whether it is a macOS VM.
    pub is_mac_os: bool,
}

/// A place in line, and what its owner asks for.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Ticket {
    /// The name of the ticket.
    pub name: String,
    /// Whether the instance is a macOS VM.
    #[serde(rename = "isMacOS")]
    pub is_mac_os: bool,
    /// The [`SlotLimits::total`] it asks under.
    pub total: usize,
    /// Since when it waits.
    #[serde(with = "epoch_millis")]
    pub since: Timestamp,
}

impl Record for Ticket {
    const FOLDER: Folder = Folder::Waiting;

    fn name(&self) -> &str {
        &self.name
    }
}

impl Ticket {
    fn is_fleets(&self) -> bool {
        self.name.starts_with(FLEET_TICKET_PREFIX)
    }

    /// Where it stands in line.
    fn place(&self) -> (Timestamp, &str) {
        (self.since, &self.name)
    }
}

/// Why there is no slot.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Blockage {
    /// macOS allows no further macOS VM.
    MacOs {
        /// How many there are, those of earlier waiters included.
        running: usize,
    },
    /// The host is full.
    Total {
        /// How many instances there are, those of earlier waiters included.
        running: usize,
        /// How many fit.
        limit: usize,
    },
}

impl Blockage {
    /// The reason in a sentence, for a host with this system.
    #[must_use]
    pub fn explanation(self, host: HostOs) -> String {
        match self {
            Self::MacOs { running } => {
                format!("{running} macOS VMs are running or about to and macOS allows {MAC_OS_VM_LIMIT}")
            }
            Self::Total { running, limit } => {
                let host = host.noun();
                let instances = if running == 1 { "instance is" } else { "instances are" };
                format!("{running} {instances} running or about to and this {host} fits {limit}")
            }
        }
    }
}

/// The instances that take a slot, each with whether it is a macOS VM.
struct Taken(BTreeMap<String, bool>);

impl Taken {
    /// `listed` is what the runtime says is running. A lease says what its instance is without asking the guest.
    fn new(listed: &[Occupant], leases: &[Lease]) -> Self {
        let listed = listed.iter().map(|listed| (listed.name.clone(), listed.is_mac_os));
        let leases = leases.iter().map(|lease| (lease.name.clone(), lease.is_mac_os));
        Self(listed.chain(leases).collect())
    }

    fn mac_os(&self) -> usize {
        self.0.values().filter(|is_mac_os| **is_mac_os).count()
    }

    /// What keeps one more instance out. Without a `total` only Apple's limit counts.
    fn blockage(&self, is_mac_os: bool, total: Option<usize>) -> Option<Blockage> {
        let mac_os = self.mac_os();
        if is_mac_os && mac_os >= MAC_OS_VM_LIMIT {
            return Some(Blockage::MacOs { running: mac_os });
        }
        let running = self.0.len();
        total
            .filter(|limit| running >= *limit)
            .map(|limit| Blockage::Total { running, limit })
    }
}

impl InstanceLedger {
    /// Records `lease` as this process's when it fits, and returns `None`. Otherwise it returns why not and leaves a
    /// ticket with the name in `ticket`, or keeps the one that is there, so the place in line is not lost.
    ///
    /// `listed` is what the runtime itself says is running, kinhin's or not.
    ///
    /// # Errors
    /// When the ledger cannot be read or written. Nothing was admitted then.
    pub fn admit(
        &self,
        lease: &Lease,
        limits: SlotLimits,
        listed: &[Occupant],
        ticket: Option<&str>,
    ) -> Result<Option<Blockage>, LedgerError> {
        self.files.exclusive(|| {
            let leases = self.leases()?.live;
            let waiting = self.waiting()?;
            let own = waiting.iter().find(|waiter| Some(&*waiter.name) == ticket);
            let since = own.map_or(lease.since, |own| own.since);
            let place = (since, ticket.unwrap_or(&lease.name));
            let from_fleet = !lease.name.starts_with(TASK_INSTANCE_PREFIX);

            let mut taken = Taken::new(listed, &leases);
            taken.0.remove(&lease.name);
            let mut total = limits.total;
            let mut has_tasks = leases.iter().any(|lease| lease.name.starts_with(TASK_INSTANCE_PREFIX));
            for waiter in waiting.iter().filter(|waiter| waiter.place() < place) {
                // The fleet puts its own instances in order itself.
                if from_fleet && waiter.is_fleets() {
                    continue;
                }
                // One that Apple's limit holds back takes nothing: the limit already holds later macOS callers back.
                if waiter.is_mac_os && taken.mac_os() >= MAC_OS_VM_LIMIT {
                    continue;
                }
                taken.0.insert(waiter.name.clone(), waiter.is_mac_os);
                total = total.min(waiter.total);
                has_tasks |= !waiter.is_fleets();
            }

            let total = (has_tasks || !limits.total_only_with_tasks).then_some(total);
            let blockage = taken.blockage(limits.is_mac_os, total);
            if blockage.is_none() {
                self.files.write(lease)?;
                if let Some(name) = ticket {
                    self.remove_ticket(name);
                }
            } else if let Some(name) = ticket {
                self.files.write(&Ticket {
                    name: name.to_owned(),
                    is_mac_os: limits.is_mac_os,
                    total: limits.total,
                    since,
                })?;
            }
            Ok(blockage)
        })
    }

    /// Gives up a place in line. Does nothing for a ticket of another process. A failure is logged.
    pub fn withdraw(&self, ticket: &str) {
        let what = format!("withdrawing the ticket {ticket}");
        self.files.best_effort(&what, || {
            self.remove_ticket(ticket);
            Ok(())
        });
    }

    /// Gives up the places in line of this process's fleet from number `first` on. A failure is logged.
    pub fn withdraw_fleet_tickets(&self, first: usize) {
        self.files.best_effort("withdrawing the fleet's tickets", || {
            for ticket in self.waiting()? {
                let number = ticket.name.strip_prefix(FLEET_TICKET_PREFIX).map(str::parse::<usize>);
                if number.is_some_and(|number| number.map_or(true, |number| number >= first)) {
                    self.remove_ticket(&ticket.name);
                }
            }
            Ok(())
        });
    }

    /// The task that waits the longest, and what stands in its way: with `None` it takes its slot at its next look.
    ///
    /// # Errors
    /// When the ledger cannot be read.
    pub fn first_waiting_task(&self, listed: &[Occupant]) -> Result<Option<(Ticket, Option<Blockage>)>, LedgerError> {
        self.files.exclusive(|| {
            let waiting = self.waiting()?;
            let Some(first) = waiting.into_iter().find(|ticket| !ticket.is_fleets()) else {
                return Ok(None);
            };
            let taken = Taken::new(listed, &self.leases()?.live);
            let blockage = taken.blockage(first.is_mac_os, Some(first.total));
            Ok(Some((first, blockage)))
        })
    }

    /// The tickets of the waiters that are alive, first come first. Removes those of dead ones. Only while the ledger is
    /// locked.
    fn waiting(&self) -> Result<Vec<Ticket>, LedgerError> {
        let mut tickets = self.files.read_all::<Ticket>()?;
        for Ticket { name, .. } in &tickets.dead {
            let removed = self.files.remove(Folder::Waiting, name);
            self.files.log_failure(&format!("removing the ticket {name}"), removed);
        }
        tickets.live.sort_by(|a, b| a.place().cmp(&b.place()));
        Ok(tickets.live)
    }

    /// Only this process's own: another's ticket is its own to withdraw. Only while the ledger is locked.
    fn remove_ticket(&self, name: &str) {
        if let Some(held) = self.files.take(Folder::Waiting, name) {
            let removed = self.files.remove(Folder::Waiting, name);
            self.files.log_failure(&format!("removing the ticket {name}"), removed);
            drop(held);
        }
    }
}
