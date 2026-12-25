//! The Tart images: the default one (`image:` and the keys beside it) and those in `images:`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{InstanceNaming, ToolchainsConfig};

use crate::catalog::ToolchainPlatform;
use crate::error::Result;
use crate::fleet::Fleet;
use crate::image_updates::{self, ImageUpdateMode};
use crate::text::{has_label, is_word, label_set, trim_spaces};
use crate::value::{at_least, script, total};
use crate::{tart_image, toolchains, written};

/// The image runner VMs are cloned from when `image:` is left out.
pub const DEFAULT_IMAGE: &str = "tahoe-base";

/// A Tart image, which `kinhin image prepare` makes and runner VMs are cloned from.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Image {
    /// The name of its VM: `image:` or `images[].name`.
    pub name: String,
    /// `base_image`: what it is made from, or `None` for the default macOS image.
    pub base_image: Option<String>,
    /// Its labels as written: `image_labels` or `images[].labels`. See [`Image::advertised_labels`].
    pub labels: Option<Vec<String>>,
    /// `warm_pool`: clones to keep booted but not registered. For the default image, [`Fleet::warm_pool`] has it.
    pub warm_pool: i64,
    /// `min_idle`: idle runners to keep.
    pub min_idle: i64,
    /// `update`: what to do about a newer base, or `None` for `image_updates.mode`.
    pub update: Option<ImageUpdateMode>,
    /// `toolchains`: what is installed in it.
    pub toolchains: Option<ToolchainsConfig>,
    /// `provision_script`: a script to run in it when it is prepared, instead of the one in `tart:`.
    pub provision_script: Option<String>,
}

impl Image {
    /// The labels its runners register with besides those of the fleet: its own and those of its toolchains.
    #[must_use]
    pub fn advertised_labels(&self) -> Option<Vec<String>> {
        toolchains::advertised_labels(self.labels.as_deref(), self.toolchains.as_ref(), self.platform())
    }

    /// Whether the config says that this is a Linux image.
    #[must_use]
    pub fn is_linux(&self) -> bool {
        self.platform() == ToolchainPlatform::Linux
    }

    /// The labels that name the tools in it. A job is not asked for them.
    #[must_use]
    pub fn derived_labels(&self) -> Vec<String> {
        toolchains::derived_labels(self.toolchains.as_ref(), self.platform())
    }

    fn platform(&self) -> ToolchainPlatform {
        platform(self.base_image.as_deref())
    }
}

/// The system of an image made from `base`, as far as its name tells.
pub(crate) fn platform(base: Option<&str>) -> ToolchainPlatform {
    if base.is_some_and(tart_image::is_linux) {
        ToolchainPlatform::Linux
    } else {
        ToolchainPlatform::MacOs
    }
}

/// Reads the default image and `images:`. `toolchains` are those of the default image.
pub(crate) fn read(
    written: &written::Config,
    toolchains: Option<ToolchainsConfig>,
    fleet: &Fleet,
    naming: &InstanceNaming,
) -> Result<(Image, Vec<Image>)> {
    let name = written.image.as_deref().unwrap_or(DEFAULT_IMAGE);
    if name.is_empty() {
        invalid!("image must not be empty");
    }
    check_base(written.base_image.as_deref(), "base_image")?;
    let mut default = Image {
        name: name.to_owned(),
        base_image: written.base_image.clone(),
        toolchains,
        ..Image::default()
    };
    let images = Reader::new(name, written.image.is_none(), naming).read(written.images.as_deref(), fleet)?;
    check_default_labels(written.image_labels.as_deref(), default.is_linux())?;
    default.labels.clone_from(&written.image_labels);
    default.min_idle = at_least(written.image_min_idle, 0, "image_min_idle", "")?.unwrap_or(0);
    check_warm_pools(&images, fleet)?;
    Ok((default, images))
}

fn check_base(base: Option<&str>, key: &str) -> Result<()> {
    if let Some(problem) = base.and_then(tart_image::problem) {
        invalid!("{key} {problem}");
    }
    Ok(())
}

fn check_default_labels(labels: Option<&[String]>, is_linux: bool) -> Result<()> {
    let labels = labels.unwrap_or_default();
    if has_blank(labels) {
        invalid!("image_labels must not contain empty labels");
    }
    if is_linux && has_label(labels, "macos") {
        invalid!(
            "image_labels must not include 'macos' when base_image is a Linux image: its runners cannot advertise \
             macOS-only labels, so a job asking for them could never land on it"
        );
    }
    Ok(())
}

pub(crate) fn has_blank(labels: &[String]) -> bool {
    labels.iter().any(|label| trim_spaces(label).is_empty())
}

/// Warm VMs count towards `max_runners`, so all of them together have to fit.
fn check_warm_pools(images: &[Image], fleet: &Fleet) -> Result<()> {
    let most = fleet.max_runners;
    for Image { name, warm_pool, .. } in images {
        if *warm_pool > most {
            invalid!("images: {name} warm_pool ({warm_pool}) must be <= max_runners ({most})");
        }
    }
    let warm = total(images.iter().map(|image| image.warm_pool).chain([fleet.warm_pool]));
    if warm > i128::from(most) {
        invalid!("warm_pool across the base image and images: ({warm}) must be <= max_runners ({most})");
    }
    Ok(())
}

/// Reads `images:`, whose entries all need a name and labels of their own.
struct Reader<'a> {
    default: &'a str,
    /// The file has no `image:`, so an error has to say where the name comes from.
    default_is_implied: bool,
    naming: &'a InstanceNaming,
    /// The entry that has each name.
    taken: BTreeMap<String, usize>,
    label_sets: BTreeSet<BTreeSet<String>>,
}

impl<'a> Reader<'a> {
    const fn new(default: &'a str, default_is_implied: bool, naming: &'a InstanceNaming) -> Self {
        Self {
            default,
            default_is_implied,
            naming,
            taken: BTreeMap::new(),
            label_sets: BTreeSet::new(),
        }
    }

    fn read(mut self, written: Option<&[written::ImageEntry]>, fleet: &Fleet) -> Result<Vec<Image>> {
        let entries = written.unwrap_or_default().iter().enumerate();
        entries
            .map(|(index, entry)| self.read_one(index, entry, fleet))
            .collect()
    }

    fn read_one(&mut self, index: usize, written: &written::ImageEntry, fleet: &Fleet) -> Result<Image> {
        let key = format!("images[{index}]");
        let name = self.claim(index, written.name.as_deref().unwrap_or_default())?;
        check_base(written.base_image.as_deref(), &format!("{key}.base_image"))?;
        let platform = platform(written.base_image.as_deref());
        let labels = written.labels.as_deref().unwrap_or_default();
        if has_blank(labels) {
            invalid!("{key}.labels must not contain empty labels");
        }
        if platform == ToolchainPlatform::Linux && has_label(labels, "macos") {
            invalid!(
                "{key}.labels must not include 'macos' on a Linux base_image: its runners cannot advertise macOS-only \
                 labels, so a job asking for them could never land on it"
            );
        }
        let toolchains = toolchains::read_target(written.toolchains.as_ref(), &format!("{key}.toolchains"), platform)?;
        let mut image = Image {
            name,
            base_image: written.base_image.clone(),
            labels: written.labels.clone(),
            toolchains,
            ..Image::default()
        };
        self.check_labels(&image, &key, fleet)?;
        image.warm_pool = at_least(written.warm_pool, 0, &format!("{key}.warm_pool"), "")?.unwrap_or(0);
        image.min_idle = at_least(written.min_idle, 0, &format!("{key}.min_idle"), "")?.unwrap_or(0);
        image.update = image_updates::mode(written.update.as_deref(), &format!("{key}.update"))?;
        image.provision_script = script(written.provision_script.as_deref(), &format!("{key}.provision_script"))?;
        Ok(image)
    }

    /// `name` for the entry at `index`, when it is a usable name that is still free.
    fn claim(&mut self, index: usize, name: &str) -> Result<String> {
        let key = format!("images[{index}].name");
        if name.is_empty() {
            invalid!("{key} is required");
        }
        let is_first = |c: char| c.is_ascii_alphanumeric();
        if name.len() > 64 || !is_word(name, is_first, |c| is_first(c) || "._-".contains(c)) {
            invalid!(
                "{key} '{name}' is not valid. Use letters, numbers, '.', '_' or '-', starting with a letter or number"
            );
        }
        if self.naming.is_ours(name) {
            invalid!(
                "{key} '{name}' must not start with 'kinhin-' or 'orchard-': those names are reserved for runner VMs"
            );
        }
        if name == self.default && self.default_is_implied {
            invalid!(
                "{key} '{name}' clashes with image:, which is not set and so defaults to '{name}'. Rename this images: \
                 entry, or set image: to the name of the macOS image you prepared"
            );
        }
        if name == self.default {
            invalid!(
                "{key} '{name}' is the same as image: '{name}'. image: is the default macOS image and images: are \
                 extra ones, so each needs its own name: rename this images: entry, or change image:"
            );
        }
        if let Some(earlier) = self.taken.insert(name.to_owned(), index) {
            invalid!(
                "{key} '{name}' is already used by images[{earlier}].name. Each images: entry needs its own name: \
                 rename one of them"
            );
        }
        Ok(name.to_owned())
    }

    fn check_labels(&mut self, image: &Image, key: &str, fleet: &Fleet) -> Result<()> {
        let derived = image.derived_labels();
        toolchains::refuse_derived(image.labels.as_deref(), &derived, &format!("{key}.labels"))?;
        let advertised = label_set(&image.advertised_labels().unwrap_or_default());
        if !advertised.is_empty() && !self.label_sets.insert(advertised) {
            invalid!("{key}.labels duplicate another image's labels, so jobs could not tell them apart");
        }
        if takes_fleet_jobs(image, fleet) {
            invalid!(
                "{key}.labels must include a label that is not already in the fleet labels: (and, with no labels, its \
                 toolchains must derive none of them), or every job would match this image"
            );
        }
        Ok(())
    }
}

/// Whether a job that asks only for labels of the fleet could go to `image`. A job goes to an image when it asks for
/// all of its written labels, so one of them has to be new. Without any, each derived label is enough.
fn takes_fleet_jobs(image: &Image, fleet: &Fleet) -> bool {
    let is_fleet_label = |label: &String| has_label(&fleet.labels, label);
    match image.labels.as_deref() {
        None | Some([]) => image.derived_labels().iter().any(is_fleet_label),
        Some(labels) => labels.iter().all(is_fleet_label),
    }
}

/// Checks the labels of the default image against the others.
pub(crate) fn check_default(default: &Image, images: &[Image], fleet: &Fleet) -> Result<()> {
    toolchains::refuse_derived(default.labels.as_deref(), &default.derived_labels(), "image_labels")?;
    let own = label_set(&default.advertised_labels().unwrap_or_default());
    if own.is_empty() {
        return Ok(());
    }
    if takes_fleet_jobs(default, fleet) {
        invalid!(
            "image_labels must include a label that is not already in the fleet labels:, or every job would match the \
             default image"
        );
    }
    for image in images {
        if label_set(&image.advertised_labels().unwrap_or_default()) == own {
            invalid!(
                "image_labels duplicate the labels of images: {}, so jobs could not tell them apart",
                image.name
            );
        }
    }
    Ok(())
}
