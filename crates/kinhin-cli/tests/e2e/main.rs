//! The real binary as a daemon, with a Gitea that a test runs and a `docker` that is a shell script. On Unix, because the
//! RPC has no transport on Windows yet.
#![cfg(test)]
#![cfg(unix)]

mod host;
mod scenarios;
