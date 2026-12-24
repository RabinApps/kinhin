//! The parameters of `config_edit`.

use kinhin_config::{Edit, EntryList, Setting, Values};
use kinhin_schema::rpc::{
    ConfigEditRequest, ConfigEditRequestEdit, ConfigEditRequestEditAction, ConfigEditRequestEditList,
    ConfigEditRequestEditValue,
};

use super::Call;

/// What a client changes in the config file.
#[derive(Clone, Debug, PartialEq)]
pub enum ConfigChange {
    /// Only what these name.
    Edits(Vec<Edit>),
    /// All of it.
    Text(String),
}

/// The call that `asked` stands for. `None` when it says two things at once, too little, or something that this version
/// does not know: the edit of a newer client must not be made by half.
pub(super) fn change(asked: ConfigEditRequest) -> Option<Call> {
    let change = match (asked.edits, asked.text) {
        (Some(edits), None) => ConfigChange::Edits(edits.into_iter().map(edit).collect::<Option<_>>()?),
        (None, Some(text)) => ConfigChange::Text(text),
        (Some(_), Some(_)) | (None, None) => return None,
    };
    Some(Call::ConfigEdit {
        revision: asked.revision,
        change,
    })
}

fn edit(asked: ConfigEditRequestEdit) -> Option<Edit> {
    let values = asked.values.unwrap_or_default().into_iter().map(value);
    let values = values.collect::<Option<Values>>()?;
    let entry = asked.list.as_ref().and_then(list).zip(asked.name);
    match (asked.action, entry) {
        (ConfigEditRequestEditAction::Set, None) => Some(Edit::Set(values)),
        (ConfigEditRequestEditAction::Add, Some((list, name))) => Some(Edit::Add { list, name, values }),
        (ConfigEditRequestEditAction::Update, Some((list, name))) => Some(Edit::Update {
            list,
            name,
            new_name: asked.new_name,
            values,
        }),
        (ConfigEditRequestEditAction::Remove, Some((list, name))) => Some(Edit::Remove { list, name }),
        _ => None,
    }
}

const fn list(asked: &ConfigEditRequestEditList) -> Option<EntryList> {
    match asked {
        ConfigEditRequestEditList::Accounts => Some(EntryList::Accounts),
        ConfigEditRequestEditList::Images => Some(EntryList::Images),
        ConfigEditRequestEditList::ContainerPools => Some(EntryList::ContainerPools),
        ConfigEditRequestEditList::Routes => Some(EntryList::Routes),
        ConfigEditRequestEditList::Webhooks => Some(EntryList::Webhooks),
        ConfigEditRequestEditList::Unknown(_) => None,
    }
}

/// A key and its value. Without one the key is removed.
fn value(asked: ConfigEditRequestEditValue) -> Option<(String, Option<Setting>)> {
    let settings = [
        asked.flag.map(Setting::Flag),
        asked.number.map(Setting::Number),
        asked.text.map(Setting::Text),
        asked.list.map(Setting::List),
        asked.shares.map(Setting::Shares),
    ];
    let mut settings = settings.into_iter().flatten();
    let setting = settings.next();
    settings.next().is_none().then_some((asked.key, setting))
}
