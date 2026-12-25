//! The real binary as a daemon, with a Gitea that a test runs and a `docker` that is a shell script. On Unix, because
//! Windows runs no shell scripts and has no signals to end a daemon with.
#![cfg(test)]
#![cfg(unix)]

mod host;
mod jobs;
mod scenarios;
