//! `image:`, `images:` and `image_updates:`.

use kinhin_config::{Image, ImageUpdateMode, ImageUpdates};

use crate::support::{assert_loads, assert_refused, config, texts};

fn named(name: &str) -> Image {
    Image {
        name: name.to_owned(),
        ..Image::default()
    }
}

// Swift: ImagesConfigTests.testParsesNamedImages, testAbsentImagesIsEmpty.
#[test]
fn the_default_image_and_the_others_are_read() {
    let minimal = config("labels: [self-hosted]");
    assert_eq!(minimal.image, named("tahoe-base"));
    assert_eq!(minimal.images, []);

    let base = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest";
    let full = config(&format!(
        "max_runners: 4\nimage: main\nbase_image: '{base}'\nimage_labels: [mac]\nimage_min_idle: 1\nimages: [{{name: \
         xcode, base_image: '{base}', labels: [xcode], warm_pool: 1, min_idle: 1, update: auto, \
         provision_script: /xcode.sh}}, {{name: plain}}]"
    ));
    let default = Image {
        base_image: Some(base.to_owned()),
        labels: Some(texts(&["mac"])),
        min_idle: 1,
        ..named("main")
    };
    assert_eq!(full.image, default);
    let xcode = Image {
        base_image: Some(base.to_owned()),
        labels: Some(texts(&["xcode"])),
        warm_pool: 1,
        min_idle: 1,
        update: Some(ImageUpdateMode::Auto),
        provision_script: Some("/xcode.sh".to_owned()),
        ..named("xcode")
    };
    assert_eq!(full.images, [xcode, named("plain")]);
}

// Swift: ImagesConfigTests.testRejectsBadNames, ImageNameMessagesTests.
#[test]
fn an_image_needs_a_name_of_its_own() {
    let longest = "a".repeat(64);
    assert_loads(&[&format!("images: [{{name: {longest}}}]"), "images: [{name: 9.a_B-c}]"]);
    assert_refused(&[
        ("image: ''", "image must not be empty"),
        ("images: [{base_image: x/y}]", "images[0].name is required"),
        (
            "images: [{name: a, provision_script: ' '}]",
            "images[0].provision_script must not be empty (remove the key or point it at a script file)",
        ),
        (
            "images: [{name: '-rf'}]",
            "images[0].name '-rf' is not valid. Use letters, numbers, '.', '_' or '-', starting with a letter or \
             number",
        ),
        (
            "images: [{name: two words}]",
            "images[0].name 'two words' is not valid. Use letters, numbers, '.', '_' or '-', starting with a letter \
             or number",
        ),
        (
            "images: [{name: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}]",
            "images[0].name 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' is not valid. Use \
             letters, numbers, '.', '_' or '-', starting with a letter or number",
        ),
        (
            "images: [{name: kinhin-xcode}]",
            "images[0].name 'kinhin-xcode' must not start with 'kinhin-' or 'orchard-': those names are reserved for \
             runner VMs",
        ),
        (
            "images: [{name: orchard-x}]",
            "images[0].name 'orchard-x' must not start with 'kinhin-' or 'orchard-': those names are reserved for \
             runner VMs",
        ),
        (
            "images: [{name: tahoe-base, labels: [xcode]}]",
            "images[0].name 'tahoe-base' clashes with image:, which is not set and so defaults to 'tahoe-base'. \
             Rename this images: entry, or set image: to the name of the macOS image you prepared",
        ),
        (
            "image: sequoia\nimages: [{name: sequoia, labels: [xcode]}]",
            "images[0].name 'sequoia' is the same as image: 'sequoia'. image: is the default macOS image and images: \
             are extra ones, so each needs its own name: rename this images: entry, or change image:",
        ),
        (
            "images: [{name: xcode, labels: [xcode]}, {name: plain}, {name: xcode, labels: [x2]}]",
            "images[2].name 'xcode' is already used by images[0].name. Each images: entry needs its own name: rename \
             one of them",
        ),
    ]);
}

// Swift: ConfigValidationMessagesTests, for base images.
#[test]
fn a_base_image_is_one_tart_can_pull() {
    assert_refused(&[
        ("base_image: ''", "base_image must not be empty"),
        ("base_image: '--privileged'", "base_image must not start with '-'"),
        (
            "images: [{name: a, base_image: 'a b'}]",
            "images[0].base_image must not contain spaces",
        ),
        (
            "images: [{name: a, base_image: 'ghcr.io/a/b@sha256:abc'}]",
            "images[0].base_image must end with a sha256 digest of 64 lowercase hex characters (sha256:<hex>)",
        ),
    ]);
}

// Swift: ConfigValidationMessagesTests and ToolchainTargetsTests.testWrittenLabelsInsideTheFleetLabelsAreRefusedEvenWithToolchains,
// testOneDerivedFleetLabelIsEnoughToRefuseAnUnlabelledImage, testImagesMayShareWrittenLabelsWhenToolchainsTellThemApart.
#[test]
fn a_job_can_tell_images_apart_by_their_labels() {
    assert_loads(&[
        "images: [{name: a, labels: [build], toolchains: {specs: [go@1.22.0]}}, {name: b, labels: [build], toolchains: \
         {specs: [go@1.23.4]}}]",
        "images: [{name: a}, {name: b, labels: []}]",
        "images: [{name: a, base_image: 'ghcr.io/cirruslabs/ubuntu:latest', labels: [linux]}]",
        "image_labels: []",
    ]);
    assert_refused(&[
        (
            "images: [{name: a, labels: ['']}]",
            "images[0].labels must not contain empty labels",
        ),
        ("image_labels: [' ']", "image_labels must not contain empty labels"),
        (
            "images: [{name: a, labels: [MacOS, x], base_image: 'ghcr.io/cirruslabs/ubuntu:latest'}]",
            "images[0].labels must not include 'macos' on a Linux base_image: its runners cannot advertise \
             macOS-only labels, so a job asking for them could never land on it",
        ),
        (
            "base_image: 'ghcr.io/cirruslabs/ubuntu:latest'\nimage_labels: [macos, x]",
            "image_labels must not include 'macos' when base_image is a Linux image: its runners cannot advertise \
             macOS-only labels, so a job asking for them could never land on it",
        ),
        (
            "images: [{name: a, labels: [x, Y]}, {name: b, labels: [y, X]}]",
            "images[1].labels duplicate another image's labels, so jobs could not tell them apart",
        ),
        (
            "labels: [mac, arm]\nimages: [{name: a, labels: [ARM]}]",
            "images[0].labels must include a label that is not already in the fleet labels: (and, with no labels, \
             its toolchains must derive none of them), or every job would match this image",
        ),
        (
            "labels: [build]\nimages: [{name: a, labels: [build], toolchains: {specs: [go@1.23.4]}}]",
            "images[0].labels must include a label that is not already in the fleet labels: (and, with no labels, \
             its toolchains must derive none of them), or every job would match this image",
        ),
        (
            "labels: [go]\nimages: [{name: a, toolchains: {specs: [go@1.23.4]}}]",
            "images[0].labels must include a label that is not already in the fleet labels: (and, with no labels, \
             its toolchains must derive none of them), or every job would match this image",
        ),
        (
            "images: [{name: a, labels: [go], toolchains: {specs: [go@1.23.4]}}]",
            "images[0].labels must not include 'go': kinhin adds it from this target's toolchains",
        ),
        (
            "images: [{name: a, toolchains: {specs: [' ']}}]",
            "images[0].toolchains: toolchains.specs entries must not be empty",
        ),
        (
            "labels: [mac]\nimage_labels: [mac]",
            "image_labels must include a label that is not already in the fleet labels:, or every job would match \
             the default image",
        ),
        (
            "labels: [go]\ntoolchains: {specs: [go@1.23.4]}",
            "image_labels must include a label that is not already in the fleet labels:, or every job would match \
             the default image",
        ),
        (
            "image_labels: [go]\ntoolchains: {specs: [go@1.23.4]}",
            "image_labels must not include 'go': kinhin adds it from this target's toolchains",
        ),
        (
            "image_labels: [x]\nimages: [{name: a}, {name: b, labels: [X]}]",
            "image_labels duplicate the labels of images: b, so jobs could not tell them apart",
        ),
    ]);
}

#[test]
fn warm_images_have_to_fit_the_fleet() {
    assert_loads(&["max_runners: 3\nwarm_pool: 1\nimages: [{name: a, labels: [a], warm_pool: 2}]"]);
    assert_refused(&[
        (
            "images: [{name: a, labels: [a], warm_pool: -1}]",
            "images[0].warm_pool must be >= 0",
        ),
        (
            "max_runners: 2\nimages: [{name: a, labels: [a], warm_pool: 3}]",
            "images: a warm_pool (3) must be <= max_runners (2)",
        ),
        (
            "max_runners: 2\nwarm_pool: 1\nimages: [{name: a, labels: [a], warm_pool: 2}]",
            "warm_pool across the base image and images: (3) must be <= max_runners (2)",
        ),
        // Swift adds these up without a check, and stops the process when they overflow.
        (
            "max_runners: 9223372036854775807\nwarm_pool: 1\nimages: [{name: a, labels: [a], warm_pool: \
             9223372036854775807}]",
            "warm_pool across the base image and images: (9223372036854775808) must be <= max_runners \
             (9223372036854775807)",
        ),
    ]);
}

// Swift: ConfigModel's effectiveImages, as ToolchainTargetsTests and MinIdleConfigTests use it.
#[test]
fn jobs_ask_for_the_default_image_when_it_has_labels_or_is_linux() {
    let names = |text: &str| -> Vec<String> {
        let images = config(text).labelled_images();
        images.into_iter().map(|image| image.name).collect()
    };
    assert_eq!(names("images: [{name: a}]"), ["a"]);
    assert_eq!(names("images: [{name: a}]\nimage_labels: [mac]"), ["a", "tahoe-base"]);
    assert_eq!(names("toolchains: {specs: [go@1.23.4]}"), ["tahoe-base"]);
    assert_eq!(names("image: l\nbase_image: 'ghcr.io/cirruslabs/ubuntu:latest'"), ["l"]);
}

// Swift: ImageUpdatesConfigTests.
#[test]
fn how_bases_are_followed() {
    let updates = |text: &str| config(text).image_updates;
    let default = ImageUpdates {
        mode: ImageUpdateMode::Notify,
        check_interval_hours: 24,
        quiet_minutes: 10,
    };
    assert_eq!(updates("image_updates: {}"), default);
    assert_eq!(updates("labels: [x]"), default);
    let full = ImageUpdates {
        mode: ImageUpdateMode::Off,
        check_interval_hours: 6,
        quiet_minutes: 30,
    };
    assert_eq!(
        updates("image_updates: {mode: off, check_interval_hours: 6, quiet_minutes: 30}"),
        full
    );
    assert_refused(&[
        (
            "image_updates: {mode: always}",
            "image_updates.mode must be one of off, notify, approve, auto, got 'always'",
        ),
        (
            "image_updates: {check_interval_hours: 0}",
            "image_updates.check_interval_hours must be between 1 and 168, got 0",
        ),
        (
            "image_updates: {check_interval_hours: 169}",
            "image_updates.check_interval_hours must be between 1 and 168, got 169",
        ),
        (
            "image_updates: {quiet_minutes: 0}",
            "image_updates.quiet_minutes must be between 1 and 1440, got 0",
        ),
        (
            "image_updates: {quiet_minutes: 1441}",
            "image_updates.quiet_minutes must be between 1 and 1440, got 1441",
        ),
        (
            "image_updates: {modee: auto}",
            "unknown key 'image_updates.modee' — did you mean 'image_updates.mode'?. Unknown keys are rejected so a \
             typo cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "images: [{name: xcode, labels: [xcode], update: sometimes}]",
            "images[0].update must be one of off, notify, approve, auto, got 'sometimes'",
        ),
    ]);
}
