//! `kinhin update`: `SelfUpdateTests`, with releases on a server of this process. Nothing real is downloaded or installed.
#![cfg(test)]

mod checks;
#[cfg(unix)]
mod folder;
mod installer;
mod world;
