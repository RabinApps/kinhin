//! The commands, run inside the test process, with a daemon that a test scripts.
#![cfg(test)]

mod alerts;
mod auth;
mod background;
mod bare;
mod bench;
mod binary;
mod cleanup;
mod config;
mod container_image;
mod control;
mod doctor;
mod eta;
mod forge_jobs;
mod heal;
mod hyperv_disk;
mod image;
mod jobs;
mod live;
mod mcp;
mod mobile;
#[cfg(target_os = "linux")]
mod outside;
mod pipeline;
mod projects;
mod repair;
mod reset;
mod runtimes;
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
mod watch;
mod workflow;
mod workflow_route;
mod world;
