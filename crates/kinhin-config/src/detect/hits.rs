//! What the files say, before it is compared with the catalog.

/// How many letters of a name or a version from a file are shown.
const MOST_SHOWN: usize = 80;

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
    /// The file that asks for it.
    pub(super) file: String,
    /// What it says, for people.
    pub(super) reason: String,
}

#[derive(Default)]
pub(super) struct Hits(pub(super) Vec<Hit>);

/// One file, whose hits go to the others.
pub(super) struct FileHits<'a> {
    hits: &'a mut Hits,
    file: &'a str,
    source: Source,
}

impl Hits {
    pub(super) fn of<'a>(&'a mut self, file: &'a str, source: Source) -> FileHits<'a> {
        FileHits {
            hits: self,
            file,
            source,
        }
    }

    pub(super) fn remove_tool(&mut self, id: &str) {
        self.0.retain(|hit| hit.is_stack || hit.id != id);
    }
}

impl FileHits<'_> {
    pub(super) fn tool(&mut self, id: &str, version: Option<&str>, reason: impl Into<String>) {
        self.add(id, false, version, reason);
    }

    pub(super) fn stack(&mut self, id: &str, version: Option<&str>, reason: impl Into<String>) {
        self.add(id, true, version, reason);
    }

    /// The file only has to be there for this.
    pub(super) fn present(&mut self, id: &str, is_stack: bool) {
        self.add(id, is_stack, None, present(self.file));
    }

    pub(super) fn add(&mut self, id: &str, is_stack: bool, version: Option<&str>, reason: impl Into<String>) {
        self.hits.0.push(Hit {
            id: id.to_owned(),
            is_stack,
            version: version.map(str::to_owned),
            source: self.source,
            file: self.file.to_owned(),
            reason: reason.into(),
        });
    }
}

/// Says that `file` is there.
pub(super) fn present(file: &str) -> String {
    format!("{} present", shown(file))
}

/// `what` and the version, or `bare` without one that can be shown.
pub(super) fn said(what: &str, version: Option<&str>, bare: impl Into<String>) -> String {
    let version = version.map(str::trim).filter(|version| is_plain(version));
    version.map_or_else(|| bare.into(), |version| format!("{what} {version}"))
}

/// Whether `version` is short and looks like a version or a range of them. Anything else could be a text that is made to
/// mislead whoever reads it.
pub(super) fn is_plain(version: &str) -> bool {
    let is_usual = |letter: char| letter.is_ascii_alphanumeric() || " .,_+-^~<>=*|/".contains(letter);
    !version.is_empty() && version.len() <= MOST_SHOWN && version.chars().all(is_usual)
}

/// The name of a file or a tool as it can be shown: short, on one line, and without letters that turn others around.
pub(super) fn shown(name: &str) -> String {
    let is_usual = |letter: char| letter.is_alphanumeric() || " ._+-@/:()[]".contains(letter);
    let letters = name.chars().map(|letter| if is_usual(letter) { letter } else { '?' });
    let mut shown: String = letters.take(MOST_SHOWN).collect();
    if name.chars().nth(MOST_SHOWN).is_some() {
        shown.push('…');
    }
    shown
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
