//! `toolchains list-images`, `toolchains --project` and `image prepare --project`. `ProjectImageService.swift`.

use kinhin_daemon::{ImageError, Images, ProjectToolchains, ToolchainsOrigin, Workshop};
use kinhin_schema::rpc::{ToolchainsImage, ToolchainsImageState};
use tokio_util::sync::CancellationToken;

use crate::failure::Failure;
use crate::output::Output;

/// `ToolchainsCommand.listImages`
pub(super) async fn list(workshop: &Workshop, output: &mut Output) -> Result<u8, Failure> {
    let (images, problem) = workshop.project_images().await;
    if let Some(why) = problem {
        output.warn(&format!("could not list tart images ({why}); sizes are not shown"));
    }
    if images.is_empty() {
        output.print("No derived project images.");
    }
    for image in images {
        let used = used(&image).unwrap_or_default();
        let (name, contents, size) = (&image.name, &image.contents, size(&image));
        output.print(&format!("{name}  {contents}  [{size}] last used {used}"));
    }
    Ok(0)
}

/// When a job had the image last.
pub(super) fn used(image: &ToolchainsImage) -> Option<String> {
    image.last_used.map(|date| date.timestamp().to_iso8601())
}

/// Never "not on disk" for an image that may well be there. `ToolchainsCommand.sizeLabel`
fn size(image: &ToolchainsImage) -> String {
    match (&image.state, image.size_gb) {
        (_, Some(size)) => format!("{size} GB disk"),
        (ToolchainsImageState::Missing, None) => "not on disk".to_owned(),
        (_, None) => "size unknown".to_owned(),
    }
}

/// Says what the jobs of the repository `project` get.
pub(super) async fn describe(
    workshop: &Workshop,
    project: &str,
    git_ref: Option<&str>,
    output: &mut Output,
) -> Result<u8, Failure> {
    let found = workshop.project_toolchains(project, git_ref).await?;
    let (contents, image) = match &found.bake {
        Some(bake) => (bake.summary(), bake.name()),
        None => ("-".to_owned(), "base image (nothing to bake)".to_owned()),
    };
    output.print(&format!("repository:  {project}"));
    output.print(&format!("source:      {}", source(&found)));
    output.print(&format!("toolchains:  {contents}"));
    output.print(&format!("image:       {image}"));
    if let Some(warning) = &found.warning {
        output.warn(warning);
    }
    Ok(0)
}

fn source(found: &ProjectToolchains) -> String {
    match &found.origin {
        ToolchainsOrigin::RepositoryFile => "from .kinhin/config.yml".to_owned(),
        ToolchainsOrigin::Project(pattern) => format!("from projects: {pattern}"),
        ToolchainsOrigin::Nobody => "no toolchains declared".to_owned(),
    }
}

/// Makes the image of the repository `project` now, so that its first job need not wait for it.
pub(in crate::commands) async fn prepare_project(
    workshop: &Workshop,
    images: &Images,
    (project, git_ref): (&str, Option<&str>),
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<Result<(), ImageError>, Failure> {
    let found = workshop.project_toolchains(project, git_ref).await?;
    if let Some(warning) = &found.warning {
        output.warn(warning);
    }
    let source = source(&found);
    let Some(bake) = &found.bake else {
        let text = format!("{project}: no toolchains to bake ({source}); jobs use the base image");
        output.print(&text);
        return Ok(Ok(()));
    };
    let made = images.prepare_project(bake, cancel).await;
    if made.is_ok() {
        output.print(&format!(
            "project image ready: {} ({}; {source})",
            bake.name(),
            bake.summary()
        ));
    }
    Ok(made)
}
