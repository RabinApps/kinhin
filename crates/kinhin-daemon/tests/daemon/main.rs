//! The whole daemon and its calls, with a fake Docker, a fake forge and a transport in memory.
#![cfg(test)]

mod alerts;
mod calls;
mod config_types;
mod edit;
mod ending;
mod eta;
mod examine;
mod healing;
mod machine;
mod reload;
mod reset;
mod setup;
mod starting;
mod terminal;
mod world;
