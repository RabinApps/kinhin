//! The commands, run inside the test process, with a daemon that a test scripts.
#![cfg(test)]

mod alerts;
mod auth;
mod binary;
mod config;
mod container_image;
mod control;
mod doctor;
mod eta;
mod heal;
mod image;
#[cfg(target_os = "linux")]
mod outside;
mod projects;
mod repair;
mod reset;
mod sandbox;
mod service;
mod setup;
mod start;
mod status;
mod support;
mod task;
mod task_check;
mod telemetry;
mod texts;
mod toolchains;
mod update;
mod video;
mod vm_image;
mod workflow;
mod world;
