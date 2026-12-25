//! The command line of `mobile`.

use std::path::PathBuf;

use clap::{Args, Subcommand};
use kinhin_features::mobile::Framework;

use super::video::ChosenCi;

/// What to do with the project of a mobile app.
#[derive(Clone, Debug, PartialEq, Eq, Subcommand)]
pub(crate) enum MobileCommand {
    /// Add fastlane lanes and the CI release workflow
    ///
    /// Works for iOS, Android, Flutter, React Native, Expo, Capacitor, Ionic, Kotlin Multiplatform and .NET MAUI projects.
    /// Files that are there stay, so running it again is safe. The workflow names the secrets that it needs.
    Init(StartMobile),
}

/// What is set up, and where.
#[derive(Args, Clone, Debug, PartialEq, Eq)]
pub(crate) struct StartMobile {
    /// The folder of the app, by default the current one
    pub(crate) dir: Option<PathBuf>,
    /// auto (what its files look like), ios, android, native, flutter, react-native, expo, capacitor, kmp or maui
    #[arg(long, value_name = "NAME", value_parser = framework)]
    pub(crate) framework: Option<ChosenFramework>,
    #[command(flatten)]
    pub(crate) ci: ChosenCi,
    /// Overwrite files that are there
    #[arg(long)]
    pub(crate) force: bool,
    /// Only show what would be written
    #[arg(long)]
    pub(crate) dry_run: bool,
}

/// How the app is built, or that its files say so.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum ChosenFramework {
    Auto,
    Named(Framework),
}

fn framework(text: &str) -> Result<ChosenFramework, String> {
    if text == "auto" {
        return Ok(ChosenFramework::Auto);
    }
    let found = Framework::ALL.into_iter().find(|framework| framework.name() == text);
    let known = || Framework::ALL.map(Framework::name).join(", ");
    found
        .map(ChosenFramework::Named)
        .ok_or_else(|| format!("it takes auto, {}", known()))
}
