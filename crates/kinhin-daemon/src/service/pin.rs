//! A base image held to the version that its registry has now. `TartBaseImage.pin` in Swift, where the app does it itself.

use kinhin_images::{ImageError, Registry, base_image_problem};
use kinhin_schema::rpc::PinImageReply;

use crate::{Answer, Refusal};

/// Only asks the registry. The client saves the answer, or does not.
pub(super) async fn pin_image(reference: &str) -> Result<Answer, Refusal> {
    if let Some(problem) = base_image_problem(reference) {
        let why = format!("'{reference}' is not a usable image reference: {problem}");
        return Err(Refusal::new(why));
    }
    let digest = Registry.digest(reference).await.map_err(|error| match error {
        // Its own words are about the releases of a runner.
        ImageError::MalformedFeed { why, .. } => {
            Refusal::new(format!("could not resolve a digest for {reference}: {why}"))
        }
        error => error.into(),
    })?;
    Answer::with(&PinImageReply {
        reference: format!("{reference}@{digest}"),
        message: format!("Pinned to {digest}"),
    })
}
