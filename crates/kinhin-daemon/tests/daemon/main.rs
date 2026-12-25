//! The whole daemon and its calls, with a fake Docker, a fake forge and a transport in memory.
#![cfg(test)]

mod accounts;
mod alerts;
mod calls;
mod config_types;
mod credentials;
mod edit;
mod ending;
mod eta;
mod examine;
mod healing;
mod images;
mod isolation;
mod jobs;
mod machine;
mod pulled;
mod reload;
mod reset;
mod setup;
mod starting;
mod task_check;
mod task_edit;
mod tasks;
mod telemetry;
mod terminal;
mod toolchains;
mod tools;
mod transfer;
mod video;
mod workflow;
mod world;
