//! Kinhin Relay against a server of its own on this machine, over a real WebSocket. Every frame that kinhin sends is
//! checked against Relay's contract (`Tests/RelayContract`).
#![cfg(test)]

mod connection;
mod contract;
mod forge;
mod machine;
mod relay;
mod replay;
mod sign_in;
#[path = "../support/mod.rs"]
#[allow(dead_code, reason = "the other forges need more of it")]
mod support;
