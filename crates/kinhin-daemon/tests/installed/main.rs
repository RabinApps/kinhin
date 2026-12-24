//! The daemon as a service, with a `launchctl` and a `systemctl` that a test scripts and folders of its own. Nothing here
//! touches the services of whoever runs it.
#![cfg(test)]

mod agent;
mod daemon;
mod restart;
mod unit;
mod world;
