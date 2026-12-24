//! The whole daemon and its calls, with a fake Docker, a fake forge and a transport in memory.
#![cfg(test)]

mod calls;
mod ending;
mod machine;
mod reload;
mod setup;
mod starting;
mod terminal;
mod world;
