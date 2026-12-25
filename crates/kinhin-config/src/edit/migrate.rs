//! From the keys of an older kinhin to those of this one. `ConfigMigrator.swift`.
//!
//! Only the lines of the old keys change. Swift drops the comments in them, and says that it moved a key which it did not
//! find in the text. Here a comment stays where its key was, and the result is compared with the old text at the end.

use std::collections::BTreeSet;
use std::ops::Range;

use super::EditError;
use super::spot::{Spot, comments, locate, slice};
use super::surgery::{Document, Step, is_equal, newline, value_of};
use super::value::Value;
use crate::yaml::{Entry, Node, boolean, integer, parse};

/// The keys that are gone. What else is in the file stays as it is, but for `accounts:`, which can get more entries.
const OLD_KEYS: [&str; 5] = ["repo", "gitea", "forgejo", "toolchains", "provision_script"];

/// What became of a config that was written for an older kinhin.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Migration {
    /// The new text: the old one when `changes` is empty.
    pub text: String,
    /// One line for each key that was translated or removed.
    pub changes: Vec<String>,
    /// One line for each thing that was left, dropped or has to be looked at.
    pub warnings: Vec<String>,
}

/// Translates the old keys in `text`. Whether the result loads is for the caller to check.
///
/// # Errors
///
/// When `text` is not YAML, and when its old keys are written in a way that only a person can take apart.
pub fn migrate(text: &str) -> Result<Migration, EditError> {
    let root = parse(text)?;
    let entries = root.and_then(|root| root.entries()).unwrap_or_default();
    let mut migrator = Migrator {
        // Every line has an end, so that lines can be put behind any of them.
        text: format!("{text}{}", if text.ends_with('\n') { "" } else { newline(text) }),
        entries: &entries,
        changes: Vec::new(),
        warnings: Vec::new(),
    };
    migrator.accounts()?;
    migrator.toolchains()?;
    migrator.provision_script();
    let Migrator {
        text: new,
        changes,
        warnings,
        ..
    } = migrator;
    if changes.is_empty() {
        let text = text.to_owned();
        return Ok(Migration {
            text,
            changes,
            warnings,
        });
    }
    if !keeps_the_rest(text, &entries, &new) {
        return Err(EditError::Unsupported(
            "the old keys cannot be translated without changing something else; edit config.yaml directly".to_owned(),
        ));
    }
    Ok(Migration {
        text: new,
        changes,
        warnings,
    })
}

/// Whether `new` still has what `old`, with these `entries`, says besides the old keys, and each of its comments.
fn keeps_the_rest(old: &str, entries: &[Entry], new: &str) -> bool {
    let Ok(Some(root)) = parse(new) else { return false };
    let mut found: Vec<_> = comments(new).into_iter().map(|(_, comment)| comment).collect();
    let mut is_kept = |comment: &String| {
        let index = found.iter().position(|found| found == comment);
        index.map(|index| found.swap_remove(index)).is_some()
    };
    let mut rest = entries.iter().filter_map(|(name, value)| Some((name.text()?, value)));
    rest.all(|(name, value)| {
        let may_change = name == "accounts" || OLD_KEYS.contains(&name);
        may_change || value_of(&root, name).is_some_and(|now| is_equal(value, &now, &mut BTreeSet::new()))
    }) && comments(old).iter().all(|(_, comment)| is_kept(comment))
}

struct Migrator<'a> {
    text: String,
    /// Those of the old text.
    entries: &'a [Entry],
    changes: Vec<String>,
    warnings: Vec<String>,
}

impl<'a> Migrator<'a> {
    /// `repo:`, `gitea:` and `forgejo:` become entries of `accounts:`.
    fn accounts(&mut self) -> Result<(), EditError> {
        let mut changes = Vec::new();
        let mut accounts = Vec::new();
        let mut keys = Vec::new();
        for key in ["repo", "gitea", "forgejo"] {
            let Some(node) = self.old(key) else { continue };
            let forge = if key == "repo" { "github" } else { key };
            let fields = node.entries().unwrap_or_default();
            let scope = if key == "repo" {
                Some(node)
            } else {
                Node::find(&fields, "scope")
            };
            let scope = scope
                .filter(|scope| !scope.is_null())
                .and_then(Node::text)
                .unwrap_or_default();
            if !scope.is_empty() {
                changes.push(format!(
                    "{key}: {scope} -> accounts: {{name: {forge}, forge: {forge}, scope: {scope}}}"
                ));
                accounts.push(self.account(key, forge, scope, &fields));
            } else if node.is_null() || node.text() == Some("") {
                let name = if key == "repo" { "GitHub" } else { key };
                changes.push(format!("{key}: (empty) removed; there was no {name} forge to migrate"));
            } else {
                let why = if key == "repo" {
                    "is not a string"
                } else {
                    "has no scope"
                };
                self.warnings
                    .push(format!("{key}: {why}; left in place for you to convert"));
                continue;
            }
            keys.push(key);
        }
        let is_there = Node::find(self.entries, "accounts").is_some();
        let mut block = Vec::new();
        if is_there && !accounts.is_empty() {
            if !self.has_open_list("accounts") {
                self.warnings.push(format!(
                    "accounts: already exists in a form the migrator cannot extend (flow style?); left {} in place — add \
                     the entries by hand",
                    keys.join(", ")
                ));
                return Ok(());
            }
            self.text = Document::read(&self.text).and_then(|mut document| {
                let mut accounts = accounts.iter();
                let added = accounts.try_for_each(|account| document.push(&[Step::Key("accounts")], account));
                added.map(|()| document.into_text())
            })?;
        } else if !accounts.is_empty() {
            let newline = newline(&self.text);
            block = vec![
                "# Migrated from the old repo:/gitea:/forgejo: keys.".to_owned(),
                format!("accounts:{}", Value::List(accounts).below(0, newline)),
            ];
        }
        // The new block is where the first of them was.
        keys.sort_by_key(|key| self.block(key).map(|block| block.start));
        for key in keys {
            self.replace(key, std::mem::take(&mut block));
        }
        self.changes.extend(changes);
        Ok(())
    }

    /// The entry for the forge that `key` describes with `fields`.
    fn account(&mut self, key: &str, forge: &str, scope: &str, fields: &[Entry]) -> Value {
        let instance = Node::find(fields, "instance").filter(|instance| !instance.is_null());
        let instance = instance.and_then(Node::text).filter(|instance| !instance.is_empty());
        if key != "repo" && instance.is_none() {
            self.warnings.push(format!(
                "{key}: has no instance; fill in `instance:` on the migrated account"
            ));
        }
        let labels = Node::find(fields, "labels").map(|labels| {
            let texts = labels.items().iter().filter_map(|label| label.text());
            texts.map(str::to_owned).collect::<Vec<_>>()
        });
        let text = |text: &str| Value::Text(text.to_owned());
        let entries = [
            ("name", Some(text(forge))),
            ("forge", Some(Value::Word(forge.to_owned()))),
            ("scope", Some(text(scope))),
            ("instance", instance.map(text)),
            ("labels", labels.map(|labels| Value::texts(&labels))),
        ];
        self.warn_about_others(key, fields, &["scope", "instance", "labels"]);
        let entries = entries.into_iter();
        Value::Map(
            entries
                .filter_map(|(name, value)| Some((name.to_owned(), value?)))
                .collect(),
        )
    }

    /// `toolchains:` is still a key. Only the bounds of the cache in it move out.
    fn toolchains(&mut self) -> Result<(), EditError> {
        let old = self
            .entries
            .iter()
            .rev()
            .find(|(name, _)| name.text() == Some("toolchains"));
        let section = old.and_then(|(_, section)| section.entries()).unwrap_or_default();
        let cache = Node::find(&section, "cache");
        let is_shared = Node::find(&section, "share_cache").is_some();
        if cache.is_none() && !is_shared || self.old("toolchains").is_none() {
            return Ok(());
        }
        let (text, mut lines, is_empty) = Document::read(&self.text).and_then(|mut document| {
            let mut comments = Vec::new();
            for key in ["cache", "share_cache"] {
                comments.extend(document.take(&[Step::Key("toolchains"), Step::Key(key)])?);
            }
            let is_empty = document.is_empty_at(&[Step::Key("toolchains")]);
            Ok((document.into_text(), comments, is_empty))
        })?;
        self.text = text;
        let bounds = cache.and_then(Node::entries).unwrap_or_default();
        if Node::find(self.entries, "toolchain_cache").is_some() && !bounds.is_empty() {
            self.changes.push("toolchains.cache removed".to_owned());
            self.warnings
                .push("toolchains.cache dropped: toolchain_cache: already exists".to_owned());
        } else if !bounds.is_empty() {
            let policy = self.cache_policy(&bounds);
            let newline = newline(&self.text);
            let block = format!("toolchain_cache:{}", Value::Map(policy.clone()).below(0, newline));
            lines.extend((!policy.is_empty()).then_some(block));
            self.changes.push("toolchains.cache -> toolchain_cache:".to_owned());
        } else if cache.is_some() {
            self.changes.push("toolchains.cache: (empty) removed".to_owned());
        }
        if is_shared {
            self.changes.push("toolchains.share_cache removed".to_owned());
            self.warnings
                .push("toolchains.share_cache dropped: set share_cache on a projects: entry instead".to_owned());
        }
        if is_empty {
            self.replace("toolchains", lines);
        } else {
            let end = self.block("toolchains").map_or(self.text.len(), |block| block.end);
            self.put(end..end, &lines);
        }
        Ok(())
    }

    fn cache_policy(&mut self, bounds: &[Entry]) -> Vec<(String, Value)> {
        const KEYS: [&str; 3] = ["auto_prune", "max_age_days", "max_gb"];
        let written = KEYS.iter().filter_map(|key| {
            let Node::Scalar(value) = Node::find(bounds, key)? else {
                return None;
            };
            let flag = boolean(value)
                .filter(|_| *key == "auto_prune")
                .map(|flag| flag.to_string());
            let number = integer(value)
                .filter(|_| *key != "auto_prune")
                .map(|number| number.to_string());
            Some(((*key).to_owned(), Value::Plain(flag.or(number)?)))
        });
        let written: Vec<_> = written.collect();
        let known: Vec<_> = written.iter().map(|(key, _)| key.as_str()).collect();
        self.warn_about_others("toolchains.cache", bounds, &known);
        written
    }

    /// The script went into every Tart image, macOS and Linux alike, so it moves to both.
    fn provision_script(&mut self) {
        let Some(node) = self.old("provision_script") else {
            return;
        };
        let Some(path) = node.text() else {
            self.warnings
                .push("provision_script: is not a string; left in place for you to convert".to_owned());
            return;
        };
        if node.is_null() || path.trim().is_empty() {
            self.replace("provision_script", Vec::new());
            self.changes.push("provision_script: (empty) removed".to_owned());
            return;
        }
        if Node::find(self.entries, "tart").is_some() {
            self.warnings.push(
                "tart: already exists; left provision_script in place — move it to tart.macos.provision_script and/or \
                 tart.linux.provision_script by hand"
                    .to_owned(),
            );
            return;
        }
        let guest = |name: &str| {
            let script = ("provision_script".to_owned(), Value::Text(path.to_owned()));
            (name.to_owned(), Value::Map(vec![script]))
        };
        let guests = Value::Map(vec![guest("macos"), guest("linux")]);
        let block = format!("tart:{}", guests.below(0, newline(&self.text)));
        self.replace("provision_script", vec![block]);
        self.changes.push(format!(
            "provision_script: {path} -> tart.macos.provision_script and tart.linux.provision_script"
        ));
        self.warnings.push(
            "provision_script now applies per guest OS: drop the tart: entry for an OS you have no Tart images of, and \
             remove any `uname -s` branching the script did for the other one"
                .to_owned(),
        );
    }

    fn warn_about_others(&mut self, key: &str, fields: &[Entry], known: &[&str]) {
        let names = fields.iter().filter_map(|(name, _)| name.text());
        let others = names.filter(|name| !known.contains(name));
        self.warnings
            .extend(others.map(|name| format!("{key}.{name} dropped: there is no place for it any more")));
    }

    /// What the old `key` says, if it has lines of its own that can be replaced.
    fn old(&mut self, key: &str) -> Option<&'a Node> {
        let node = Node::find(self.entries, key)?;
        if self.block(key).is_none() {
            self.warnings.push(format!(
                "{key}: is not on a line of its own at the top level; left in place for you to convert"
            ));
            return None;
        }
        Some(node)
    }

    /// Whether `key` has a list with items on lines of their own.
    fn has_open_list(&self, key: &str) -> bool {
        let root = locate(&self.text);
        let part = root.as_ref().and_then(|root| root.part(key));
        part.is_some_and(|part| part.value.is_block() && part.value.parts().iter().all(|item| item.key.is_none()))
    }

    /// The lines of `key` at the top level and of its value.
    fn block(&self, key: &str) -> Option<Range<usize>> {
        let root = locate(&self.text).filter(Spot::is_block)?;
        let part = root.part(key)?;
        let above = slice(&self.text, 0, part.start());
        let rest = slice(&self.text, part.value.end, self.text.len());
        let end = rest.find('\n').map_or(self.text.len(), |end| part.value.end + end + 1);
        Some(above.rfind('\n').map_or(0, |end| end + 1)..end)
    }

    /// Puts `lines` in the place of `key`, below the comments that were in it.
    fn replace(&mut self, key: &str, lines: Vec<String>) {
        // Only a key that has one is replaced.
        let block = self.block(key).unwrap_or_default();
        let own = comments(&self.text)
            .into_iter()
            .filter(|(start, _)| block.contains(start));
        let own = own.map(|(start, _)| {
            let rest = slice(&self.text, start, block.end);
            rest.lines().next().unwrap_or_default().trim_end().to_owned()
        });
        let lines: Vec<_> = own.chain(lines).collect();
        self.put(block, &lines);
    }

    fn put(&mut self, range: Range<usize>, lines: &[String]) {
        let newline = newline(&self.text);
        let lines: String = lines.iter().flat_map(|line| [line.as_str(), newline]).collect();
        self.text.replace_range(range, &lines);
    }
}
