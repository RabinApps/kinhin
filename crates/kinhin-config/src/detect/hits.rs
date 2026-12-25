//! What the files say, before it is compared with the catalog.

/// How much a version is worth. The first one wins.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub(super) enum Source {
    /// A file that only pins versions.
    Pin,
    /// What the project is built with.
    Manifest,
    /// What its CI uses.
    Workflow,
}

/// A tool or stack that a file asks for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Hit {
    /// As in the catalog, if it is there.
    pub(super) id: String,
    pub(super) is_stack: bool,
    /// As written.
    pub(super) version: Option<String>,
    pub(super) source: Source,
}

#[derive(Default)]
pub(super) struct Hits(pub(super) Vec<Hit>);

impl Hits {
    pub(super) fn tool(&mut self, id: &str, version: Option<&str>, source: Source) {
        self.add(id, false, version, source);
    }

    pub(super) fn stack(&mut self, id: &str, version: Option<&str>, source: Source) {
        self.add(id, true, version, source);
    }

    pub(super) fn remove_tool(&mut self, id: &str) {
        self.0.retain(|hit| hit.is_stack || hit.id != id);
    }

    pub(super) fn add(&mut self, id: &str, is_stack: bool, version: Option<&str>, source: Source) {
        self.0.push(Hit {
            id: id.to_owned(),
            is_stack,
            version: version.map(str::to_owned),
            source,
        });
    }
}

/// The lines of `text` that hold something.
pub(super) fn lines(text: &str) -> impl Iterator<Item = &str> {
    text.lines().filter(|line| !line.is_empty())
}

/// `line` without a comment at its end.
pub(super) fn without_comment(line: &str) -> &str {
    line.split('#').next().unwrap_or(line).trim()
}

/// `text` without spaces and quotes around it.
pub(super) fn unquoted(text: &str) -> &str {
    text.trim().trim_matches(['"', '\''])
}

/// What the first group of `pattern`, which is a constant, has in `text`.
pub(super) fn capture(pattern: &str, text: &str) -> Option<String> {
    let found = regex::Regex::new(pattern).ok();
    let found = found.and_then(|pattern| pattern.captures(text).and_then(|groups| groups.get(1)));
    found.map(|group| group.as_str().to_owned())
}
