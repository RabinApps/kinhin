//! The whole daemon and its calls, with a fake Docker, a fake forge and a transport in memory.
#![cfg(test)]

mod calls;
mod edit;
mod ending;
mod examine;
mod machine;
mod reload;
mod setup;
mod starting;
mod terminal;
mod world;
