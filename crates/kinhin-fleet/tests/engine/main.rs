//! The engine from outside, over a fake forge and a fake runtime.
//!
//! Every scenario runs twice: on one thread with a clock that jumps ahead whenever every task waits, so that the real
//! waits of the engine pass at once, and on four threads with waits of a few milliseconds. Neither depends on who runs
//! first: a scenario only waits for something to be so, or for a call it has parked. What is about long waits runs with
//! the jumping clock alone.
#![cfg(test)]

mod actions;
mod adoption;
mod apple;
mod capabilities;
mod claims;
mod connection;
mod connector;
mod control;
mod decisions;
mod eta;
mod failures;
mod forge;
mod guests;
mod healer;
mod healing;
mod held;
mod host;
mod hyperv;
mod images;
mod outside;
mod own_tokens;
mod pipelines;
mod placement;
mod project_files;
mod project_images;
mod pushed;
mod reclaim;
mod reuse;
mod runtime;
mod scale_sets;
mod scaling;
mod slots;
mod starting;
mod strict_host;
mod strict_vms;
mod sweeps;
mod swift_files;
mod tart;
#[cfg(unix)]
mod tart_program;
mod telemetry;
mod usage;
mod vm_images;
mod waiting;
mod warm;
mod watching;
mod windows;
mod world;

/// Makes both tests of each scenario.
macro_rules! scenarios {
    ($($(#[$note:meta])* $name:ident),* $(,)?) => {
        mod one_thread {
            $(
                $(#[$note])*
                #[tokio::test(start_paused = true)]
                async fn $name() {
                    super::$name($crate::world::Mode::Paused).await;
                }
            )*
        }
        mod many_threads {
            $(
                $(#[$note])*
                #[tokio::test(flavor = "multi_thread", worker_threads = 4)]
                async fn $name() {
                    super::$name($crate::world::Mode::Threads).await;
                }
            )*
        }
    };
}
pub(crate) use scenarios;
