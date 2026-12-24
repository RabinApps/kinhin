//! The whole daemon and its calls, with a fake Docker, a fake forge and a transport in memory.
#![cfg(test)]

mod calls;
mod config_types;
mod edit;
mod ending;
mod examine;
mod healing;
mod machine;
mod reload;
mod setup;
mod starting;
mod terminal;
mod world;
