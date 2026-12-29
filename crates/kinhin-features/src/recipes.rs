//! Recipes of images, which a Kinhin Pro workspace keeps, so that another machine can make the same image. Ported from
//! `Sources/KinhinKit/Pro`.
//!
//! A [`Recipe`] says what an image is made from. [`RecipeClient`] saves and downloads them, and [`SignIn`] gets the token
//! for that. `Tests/ProContract/README.md` is the contract with the service.

mod answers;
mod client;
mod credential_file;
mod document;
mod error;
mod export;
mod failure;
mod history;
mod image;
mod names;
mod pattern;
mod recipe;
mod secret_assignments;
mod secrets;
mod server;
mod sign_in;
mod transport;
mod visible;

pub use answers::{
    FinishedImage, RecipeAccount, RecipeCaller, RecipeDownload, RecipeEvent, RecipeSummary, RecipeVersion,
    RecipeWorkspace, StorageUsage,
};
pub use client::{RecipeClient, Saved};
pub use document::RecipeDocument;
pub use error::RecipeError;
pub use export::{LocalImage, RecipeDraft, RecipeSource, RecipeSources};
pub use failure::{ServiceCode, ServiceFailure};
pub use history::RecipeHistory;
pub use image::{
    ImageCarrier, ImageChange, ImagePlan, ImageStep, ImageTool, OnImageStep, PreparedImage, RecipeImageError,
};
pub use names::check_name as check_recipe_name;
pub use recipe::{Recipe, RecipeBase, RecipeGuest, RecipeRuntime};
pub use secrets::{SecretFinding, find_secrets};
pub use server::ProServer;
pub use sign_in::{SignIn, SignInRequest};
pub use visible::{numbered_lines, visible};
