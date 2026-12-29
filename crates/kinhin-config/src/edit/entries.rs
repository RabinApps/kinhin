//! The edits a form makes: settings, and the entries of the lists.

use std::rc::Rc;

use super::keys::{Kind, kind};
use super::surgery::{Document, Step};
use super::value::Value;
use super::{EditError, EntryList, Setting, Values};
use crate::containers::is_pool_name;
use crate::yaml::{Form, Node};

/// The image that kinhin builds for Linux jobs when the config names no other.
pub const LINUX_IMAGE: &str = "kinhin-ci-linux";
/// The same for an image of Windows containers.
pub const WINDOWS_IMAGE: &str = "kinhin-ci-windows";

/// The name of the webhook in `alerts.webhook:`.
const OLD_WEBHOOK: &str = "default";
const OLD_WEBHOOK_KEYS: [&str; 2] = ["alerts", "webhook"];

impl EntryList {
    /// The keys that lead to the list.
    const fn keys(self) -> &'static [&'static str] {
        match self {
            Self::Accounts => &["accounts"],
            Self::Images => &["images"],
            Self::ContainerPools => &["container", "pools"],
            Self::Routes => &["runtimes", "routes"],
            Self::Webhooks => &["alerts", "webhooks"],
        }
    }

    /// The key of an entry that has its name. A pool has none: its name is its key.
    const fn name_key(self) -> &'static str {
        match self {
            Self::Accounts | Self::Images | Self::ContainerPools | Self::Webhooks => "name",
            Self::Routes => "pattern",
        }
    }

    const fn entry(self) -> &'static str {
        match self {
            Self::Accounts => "account",
            Self::Images => "image",
            Self::ContainerPools => "container pool",
            Self::Routes => "route",
            Self::Webhooks => "webhook",
        }
    }

    fn missing(self, name: &str) -> EditError {
        EditError::Unsupported(format!("no {} named '{name}' in config.yaml", self.entry()))
    }

    fn check_new(self, document: &Document, name: &str) -> Result<(), EditError> {
        if self == Self::ContainerPools && !is_pool_name(name) {
            return Err(EditError::Validation(format!(
                "pool name '{name}' must be lowercase letters, digits and inner '-', at most 32 characters (it becomes \
                 the label kinhin-container-<name>)"
            )));
        }
        match self.find(document, name) {
            Some(_) => Err(EditError::Validation(format!(
                "a{} named '{name}' already exists",
                self.with_n()
            ))),
            None => Ok(()),
        }
    }

    /// The entry's kind with the end of its article.
    fn with_n(self) -> String {
        let is_vowel = matches!(self, Self::Accounts | Self::Images);
        format!("{} {}", if is_vowel { "n" } else { "" }, self.entry())
    }

    /// Where the entry `name` is.
    fn find<'a>(self, document: &Document, name: &'a str) -> Option<Vec<Step<'a>>> {
        let list = document.get(self.keys());
        let is_named = |entry: &Rc<Node>| {
            let entries = entry.entries().unwrap_or_default();
            Node::find(&entries, self.name_key()).and_then(Node::text) == Some(name)
        };
        let step = match self {
            Self::ContainerPools => pools(document)
                .iter()
                .any(|pool| pool == name)
                .then_some(Step::Key(name)),
            _ => list
                .and_then(|list| list.items().iter().position(is_named))
                .map(Step::Item),
        };
        let is_old = self == Self::Webhooks && name == OLD_WEBHOOK && document.get(&OLD_WEBHOOK_KEYS).is_some();
        match step {
            None if is_old => Some(steps(&OLD_WEBHOOK_KEYS)),
            step => Some([steps(self.keys()), vec![step?]].concat()),
        }
    }
}

/// Changes settings.
pub(super) fn set(document: &mut Document, values: &Values) -> Result<(), EditError> {
    for (key, setting) in values {
        let kind = kind(None, key)?;
        let keys: Vec<_> = key.split('.').collect();
        let is_on = *setting == Some(Setting::Flag(true));
        if let [section, name, ..] = *keys.as_slice()
            && is_missing(document, &[section])
        {
            match (section, name) {
                ("container" | "docker", "enabled") if is_on => {
                    document.set(&[Step::Key(section)], &usual(section))?;
                    continue;
                }
                // It is off already.
                (_, "enabled") if setting.is_some() && !is_on => continue,
                ("container", _) => return Err(no_container()),
                ("docker", _) => return Err(EditError::Unsupported("Docker isn't enabled in config.yaml".to_owned())),
                _ => {}
            }
        }
        // Its options are only there when it is on.
        if key == "container.docker" && is_on && has_options(document, &keys) {
            continue;
        }
        write(document, &[], kind, key, setting.as_ref())?;
    }
    Ok(())
}

/// Adds an entry to a list.
pub(super) fn add(document: &mut Document, list: EntryList, name: &str, values: &Values) -> Result<(), EditError> {
    if list == EntryList::ContainerPools && is_missing(document, &["container"]) {
        return Err(no_container());
    }
    list.check_new(document, name)?;
    if list == EntryList::Webhooks {
        move_old_webhook(document)?;
    }
    let mut place = steps(list.keys());
    if list == EntryList::ContainerPools {
        place.push(Step::Key(name));
        document.set(&place, &Value::Map(Vec::new()))?;
    } else {
        let index = document.get(list.keys()).map_or(0, |list| list.items().len());
        let entry = vec![(list.name_key().to_owned(), Value::Text(name.to_owned()))];
        document.push(&place, &Value::Map(entry))?;
        place.push(Step::Item(index));
    }
    write_all(document, list, &place, name, values)
}

/// Changes an entry of a list.
pub(super) fn update(
    document: &mut Document,
    list: EntryList,
    name: &str,
    new_name: Option<&str>,
    values: &Values,
) -> Result<(), EditError> {
    let new_name = new_name.filter(|new_name| *new_name != name);
    if new_name.is_some() && list == EntryList::Webhooks && name == OLD_WEBHOOK {
        move_old_webhook(document)?;
    }
    let mut place = list.find(document, name).ok_or_else(|| list.missing(name))?;
    if let Some(new_name) = new_name {
        list.check_new(document, new_name)?;
        if list == EntryList::ContainerPools {
            document.rename(&place, new_name)?;
            place = [steps(list.keys()), vec![Step::Key(new_name)]].concat();
        } else {
            let place = [place.as_slice(), &[Step::Key(list.name_key())]].concat();
            document.set(&place, &Value::Text(new_name.to_owned()))?;
        }
    }
    write_all(document, list, &place, new_name.unwrap_or(name), values)
}

/// Removes an entry from a list, and the list with its last entry.
pub(super) fn remove(document: &mut Document, list: EntryList, name: &str) -> Result<(), EditError> {
    let place = list.find(document, name).ok_or_else(|| list.missing(name))?;
    let count = match list {
        EntryList::ContainerPools => pools(document).len(),
        _ => document.get(list.keys()).map_or(0, |list| list.items().len()),
    };
    if count == 1 && list == EntryList::ContainerPools {
        keep_image(document, name)?;
    }
    let is_old = place == steps(&OLD_WEBHOOK_KEYS);
    let removed = document.remove(if count == 1 && !is_old {
        place.get(..list.keys().len()).unwrap_or(&place)
    } else {
        &place
    });
    let runtimes = steps(&["runtimes"]);
    if list == EntryList::Routes && document.is_empty_at(&runtimes) {
        // Without a key it means nothing. It only stays for a comment on its line.
        document.remove_without_comments(&runtimes).unwrap_or_default();
    }
    removed
}

/// Copies the toolchains of the `container:` section into the pool `name`, if that has none.
pub(super) fn own_toolchains(document: &mut Document, name: &str) -> Result<(), EditError> {
    let list = EntryList::ContainerPools;
    let mut place = list.find(document, name).ok_or_else(|| list.missing(name))?;
    if !is_missing(document, &["container", "pools", name, "toolchains"]) {
        return Ok(());
    }
    let Some(shared) = document
        .get(&["container", "toolchains"])
        .filter(|shared| !shared.is_null())
    else {
        return Ok(());
    };
    place.push(Step::Key("toolchains"));
    document.set(&place, &copy(&shared))
}

/// Without named pools the `container:` section is the only pool, which needs an image: that of the last named one if
/// it has none of its own.
fn keep_image(document: &mut Document, pool: &str) -> Result<(), EditError> {
    if !is_missing(document, &["container", "image"]) {
        return Ok(());
    }
    for key in ["image", "base_image", "platform"] {
        let text = document
            .get(&["container", "pools", pool, key])
            .filter(|text| !text.is_null());
        let text = text.and_then(|text| text.text().map(str::to_owned));
        let usual = (key == "image").then(|| LINUX_IMAGE.to_owned());
        if let Some(text) = text.or(usual) {
            document.set(&steps(&["container", key]), &Value::Text(text))?;
        }
    }
    Ok(())
}

/// Makes the webhook in `alerts.webhook:` the first one of the list: the loader takes one or the other.
fn move_old_webhook(document: &mut Document) -> Result<(), EditError> {
    let Some(old) = document.get(&OLD_WEBHOOK_KEYS) else {
        return Ok(());
    };
    let entries = old.entries().unwrap_or_default();
    // Without a URL it is no webhook.
    if Node::find(&entries, "url").is_some_and(|url| !url.is_null()) {
        let name = ("name".to_owned(), Value::Text(OLD_WEBHOOK.to_owned()));
        let others = entries
            .iter()
            .filter_map(|(key, value)| key.text().map(|key| (key.to_owned(), copy(value))));
        let others = others.filter(|(key, _)| key != "name");
        let entry = Value::Map([name].into_iter().chain(others).collect());
        document.push(&steps(EntryList::Webhooks.keys()), &entry)?;
    }
    document.remove_without_comments(&steps(&OLD_WEBHOOK_KEYS))
}

/// What `node` says, to write it elsewhere.
fn copy(node: &Node) -> Value {
    if let Some(entries) = node.entries() {
        // A config that loads has no other keys.
        let named = entries.iter().map(|(key, value)| (key.text(), value));
        let entries = named.filter_map(|(key, value)| key.map(|key| (key.to_owned(), copy(value))));
        return Value::Map(entries.collect());
    }
    match node {
        Node::Scalar(scalar) if scalar.form == Form::Plain => Value::Plain(scalar.text.clone()),
        Node::Scalar(scalar) => Value::Text(scalar.text.clone()),
        Node::Sequence(_) | Node::Mapping(_) => Value::List(node.items().iter().map(|item| copy(item)).collect()),
    }
}

/// Writes the keys of the entry `name`, which is at `place`.
fn write_all(
    document: &mut Document,
    list: EntryList,
    place: &[Step],
    name: &str,
    values: &Values,
) -> Result<(), EditError> {
    for (key, setting) in values {
        let kind = kind(Some(list), key)?;
        let is_on = *setting == Some(Setting::Flag(true));
        if list == EntryList::ContainerPools && is_on {
            match key.as_str() {
                "docker" if has_options(document, &["container", "pools", name, "docker"]) => continue,
                "default" => {
                    // There is one default pool: this one takes the mark from the other.
                    for other in pools(document).iter().filter(|other| *other != name) {
                        document.remove(&steps(&["container", "pools", other, "default"]))?;
                    }
                }
                _ => {}
            }
        }
        write(document, place, kind, key, setting.as_ref())?;
    }
    Ok(())
}

/// Sets or removes `key`, whose dots lead from `place` to it.
fn write(
    document: &mut Document,
    place: &[Step],
    kind: Kind,
    key: &str,
    setting: Option<&Setting>,
) -> Result<(), EditError> {
    let keys: Vec<_> = key.split('.').collect();
    let full = [place, &steps(&keys)].concat();
    // `native` is what it is without the key.
    let setting =
        setting.filter(|setting| !(key == "docker.platform" && **setting == Setting::Text("native".to_owned())));
    if let Some(value) = setting.map(|setting| kind.value(key, setting)).transpose()?.flatten() {
        return document.set(&full, &value);
    }
    document.remove(&full)?;
    // These say nothing without their keys. An empty section can say something.
    let parent = full.get(..full.len() - 1).unwrap_or_default();
    let is_group = matches!(parent.last(), Some(Step::Key("toolchains" | "scale_set")));
    if is_group && document.is_empty_at(parent) {
        document.remove(parent)
    } else {
        Ok(())
    }
}

/// The section that a runtime gets when it is switched on for the first time.
fn usual(section: &str) -> Value {
    let numbers: &[(&str, i64)] = if section == "container" {
        &[("cpus", 4), ("memory_gb", 8)]
    } else {
        &[("cpus", 2), ("memory_gb", 4), ("max_slots", 8)]
    };
    let image = ("image".to_owned(), Value::Text(LINUX_IMAGE.to_owned()));
    let numbers = numbers
        .iter()
        .map(|(key, number)| ((*key).to_owned(), Value::Plain(number.to_string())));
    Value::Map([image].into_iter().chain(numbers).collect())
}

/// The names of the container pools.
pub(super) fn pools(document: &Document) -> Vec<String> {
    let entries = document
        .get(EntryList::ContainerPools.keys())
        .and_then(|pools| pools.entries());
    let entries = entries.unwrap_or_default();
    entries
        .iter()
        .filter_map(|(name, _)| name.text().map(str::to_owned))
        .collect()
}

/// Whether there are keys below `keys`.
fn has_options(document: &Document, keys: &[&str]) -> bool {
    document.get(keys).is_some_and(|options| !options.pairs().is_empty())
}

fn is_missing(document: &Document, keys: &[&str]) -> bool {
    document.get(keys).is_none_or(|node| node.is_null())
}

fn no_container() -> EditError {
    EditError::Unsupported("Apple container isn't enabled in config.yaml".to_owned())
}

fn steps<'a>(keys: &[&'a str]) -> Vec<Step<'a>> {
    keys.iter().copied().map(Step::Key).collect()
}
