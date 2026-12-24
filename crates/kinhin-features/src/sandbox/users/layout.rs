//! Names, numbers and places of the sandbox users. `SandboxUserPool.swift` and `EphemeralUser.swift`.
//!
//! Every name and path follows from a number that is checked here, so nothing that was read from a file is used as one.

use std::ops::RangeInclusive;

use kinhin_core::os::FileKind;
use serde::{Deserialize, Serialize};

use super::super::root_files::{Done, ROOT, RootFiles, refused};

/// Holds the list of what was installed, the locks and the home of each user.
pub const USERS_ROOT: &str = "/private/var/kinhin-sandbox";
/// Installs or repairs the sandbox users.
pub const INSTALL_USERS: &str = r#"sudo "$(command -v kinhin)" sandbox setup"#;

pub(super) const MANIFEST: &str = "/private/var/kinhin-sandbox/manifest.json";
pub(super) const LOCKS: &str = "/private/var/kinhin-sandbox/locks";
/// The homes of the users for one run, and a file for each slot.
pub(super) const RUNS: &str = "/private/var/kinhin-sandbox/runs";
pub(super) const PROGRAMS: &str = "/private/var/kinhin-sandbox/bin";
/// The copy of kinhin that `sudo` starts.
pub(super) const PROGRAM: &str = "/private/var/kinhin-sandbox/bin/kinhin";
/// The copy of the helper beside it.
pub(super) const HELPER: &str = "/private/var/kinhin-sandbox/bin/kinhin-macos-helper";
pub(super) const SUDOERS: &str = "/private/etc/sudoers.d/kinhin-sandbox";
/// Where a user is looked up without a connection to `launchd`.
pub(super) const PASSWD: &str = "/private/etc/passwd";

/// The group of all of them, and how the names of the pool start.
pub(super) const GROUP: &str = "_kinhinsb";
/// How the names of the users for one run start. Eight digits follow.
const RUN_USER: &str = "_kinhinrun";
/// How many users a pool can have.
pub(super) const POOL: RangeInclusive<u32> = 1..=8;
pub(super) const USUAL_POOL: u32 = 2;
/// Above the numbers that macOS gives to its own services, below 500, from which on the login window shows users.
pub(super) const POOL_IDS: RangeInclusive<u32> = 450..=499;
/// The numbers of the users for one run.
pub(super) const RUN_IDS: RangeInclusive<u32> = 400..=449;
/// One for each of these numbers.
pub(super) const SLOTS: RangeInclusive<u32> = 1..=50;
/// People have numbers from here on.
pub(super) const FIRST_PERSON: u32 = 500;

pub(super) fn slot_file(slot: u32) -> String {
    format!("{RUNS}/slot-{slot}")
}

/// Whether `name` can be in a rule for `sudo` as one user and nothing else: no space or sign that means something there, not
/// `ALL`, and not written like an alias, all in capitals.
pub(super) fn is_valid_owner(name: &str) -> bool {
    let is_first = |letter: char| letter.is_ascii_alphabetic() || letter == '_';
    let is_next = |letter: char| letter.is_ascii_alphanumeric() || "_.-".contains(letter);
    let is_alias = |letter: char| letter.is_ascii_uppercase() || letter.is_ascii_digit() || letter == '_';
    let looks_like_alias = name.starts_with(|first: char| first.is_ascii_uppercase()) && name.chars().all(is_alias);
    (1..=31).contains(&name.len())
        && name.starts_with(is_first)
        && name.chars().all(is_next)
        && !looks_like_alias
        && name != "root"
        && !name.starts_with(GROUP)
}

/// One user of the pool.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Account {
    pub(super) name: String,
    pub(super) id: u32,
    pub(super) group: u32,
    pub(super) home: String,
    /// Held while a run of the Swift version uses this user.
    pub(super) lock: String,
}

/// What an installation made. It is in a file that only root can write: the only proof that a user is one of kinhin's.
///
/// The members are in the order in which Swift writes them.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub(super) struct Manifest {
    pub(super) gid: u32,
    /// Who installed it, the only one whom the rule is for.
    pub(super) owner: String,
    #[serde(rename = "ownerUID")]
    pub(super) owner_id: u32,
    pub(super) users: Vec<PoolMember>,
    pub(super) version: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub(super) struct PoolMember {
    pub(super) index: u32,
    pub(super) uid: u32,
}

impl Manifest {
    /// Whether an installation could have written it.
    fn is_valid(&self) -> bool {
        let is_unique = |member: fn(&PoolMember) -> u32| {
            let all: std::collections::BTreeSet<_> = self.users.iter().map(member).collect();
            all.len() == self.users.len()
        };
        let is_member = |user: &PoolMember| POOL.contains(&user.index) && POOL_IDS.contains(&user.uid);
        self.version == 1
            && is_valid_owner(&self.owner)
            && self.owner_id >= FIRST_PERSON
            && POOL_IDS.contains(&self.gid)
            && !self.users.is_empty()
            && self.users.iter().all(is_member)
            && is_unique(|user| user.index)
            && is_unique(|user| user.uid)
    }

    pub(super) fn accounts(&self) -> Vec<Account> {
        let mut users = self.users.clone();
        users.sort_by_key(|user| user.index);
        let account = |user: PoolMember| {
            let name = format!("{GROUP}{}", user.index);
            Account {
                id: user.uid,
                group: self.gid,
                home: format!("{USERS_ROOT}/{name}"),
                lock: format!("{LOCKS}/{name}.lock"),
                name,
            }
        };
        users.into_iter().map(account).collect()
    }

    /// The one of this Mac, or `None` when nothing is installed. It counts only when nobody but root could have written it.
    pub(super) fn load(files: RootFiles<'_>) -> Done<Option<Self>> {
        let Some(text) = files.read(MANIFEST)? else {
            return Ok(None);
        };
        let manifest = serde_json::from_str::<Self>(&text).ok().filter(Self::is_valid);
        manifest.map_or_else(
            || refused(format!("{MANIFEST} holds values that kinhin does not write")),
            |manifest| Ok(Some(manifest)),
        )
    }
}

/// A user that is made for one run and removed after it. `EphemeralUser.swift`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct PerTaskUser {
    /// Its number for `sudo`, which knows no names.
    pub(crate) slot: u32,
    pub(crate) name: String,
    pub(crate) id: u32,
    pub(crate) group: u32,
    pub(crate) home: String,
}

impl PerTaskUser {
    /// The user whose name ends with `digits`. `None` when these are not eight lower case digits.
    pub(super) fn new(slot: u32, digits: &str, id: u32, group: u32) -> Option<Self> {
        let is_digit = |digit: char| digit.is_ascii_digit() || ('a'..='f').contains(&digit);
        let is_name = digits.len() == 8 && digits.chars().all(is_digit);
        let is_known = SLOTS.contains(&slot) && RUN_IDS.contains(&id) && POOL_IDS.contains(&group);
        let name = format!("{RUN_USER}{digits}");
        (is_name && is_known).then(|| Self {
            slot,
            id,
            group,
            home: format!("{RUNS}/{name}"),
            name,
        })
    }

    /// The line about it in the file of its slot.
    pub(crate) fn record(&self) -> String {
        format!("{} {} {} {}\n", self.name, self.id, self.group, self.home)
    }

    /// Reads a record with the number of the slot in front, as `sudo` prints it.
    pub(crate) fn parse_with_slot(line: &str) -> Option<Self> {
        let (slot, record) = line.split_once(' ')?;
        Self::parse(slot.parse().ok()?, record)
    }

    /// Reads what [`record`](Self::record) wrote. `None` for anything else.
    pub(super) fn parse(slot: u32, record: &str) -> Option<Self> {
        let words: Vec<_> = record.trim_end_matches('\n').split(' ').collect();
        let [name, id, group, _] = words[..] else {
            return None;
        };
        let user = Self::new(
            slot,
            name.strip_prefix(RUN_USER)?,
            id.parse().ok()?,
            group.parse().ok()?,
        )?;
        (user.record().trim_end() == record.trim_end_matches('\n')).then_some(user)
    }
}

/// Whether there is a folder of root at `path` that nobody else can change. What is on the way there was looked at too.
pub(super) fn has_root_folder(files: RootFiles<'_>, path: &str) -> Done<bool> {
    let found = files.look(path)?;
    let is_good = |held: &kinhin_core::tree::Held| {
        held.kind == FileKind::Directory && held.owner == ROOT && held.mode & 0o022 == 0
    };
    Ok(found.as_ref().is_some_and(is_good))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_plain_name_gets_into_a_rule() {
        for good in ["ann", "_ann", "Ann.Lee-2", "ALLy", "a"] {
            assert!(is_valid_owner(good), "{good}");
        }
        for bad in [
            "",
            "ALL",
            "ANN",
            "A_1",
            "ann lee",
            "ann,root",
            "%staff",
            "#0",
            "1ann",
            "ann=",
            "ann\n",
            "root",
            "_kinhinsb1",
            "änn",
            "a:b",
            "a\\b",
            &"a".repeat(32),
        ] {
            assert!(!is_valid_owner(bad), "{bad}");
        }
    }

    fn manifest() -> Manifest {
        Manifest {
            gid: 450,
            owner: "ann".to_owned(),
            owner_id: 501,
            users: vec![PoolMember { index: 2, uid: 452 }, PoolMember { index: 1, uid: 451 }],
            version: 1,
        }
    }

    #[test]
    fn a_list_is_the_one_of_swift() {
        let text = r#"{"gid":450,"owner":"ann","ownerUID":501,"users":[{"index":2,"uid":452},{"index":1,"uid":451}],"version":1}"#;
        assert_eq!(serde_json::to_string(&manifest()).unwrap(), text);
        assert!(manifest().is_valid());
        let accounts = manifest().accounts();
        assert_eq!((accounts[0].name.as_str(), accounts[0].id), ("_kinhinsb1", 451));
        assert_eq!(accounts[1].home, "/private/var/kinhin-sandbox/_kinhinsb2");
        assert_eq!(accounts[1].lock, "/private/var/kinhin-sandbox/locks/_kinhinsb2.lock");
    }

    #[test]
    fn a_list_with_anything_else_is_not_believed() {
        let changes: [fn(&mut Manifest); 9] = [
            |list| list.version = 2,
            |list| list.owner = "ALL".to_owned(),
            |list| list.owner_id = 0,
            |list| list.gid = 20,
            |list| list.users.clear(),
            |list| list.users[0].index = 9,
            |list| list.users[0].uid = 501,
            |list| list.users[0].index = 1,
            |list| list.users[0].uid = 451,
        ];
        for (number, change) in changes.iter().enumerate() {
            let mut list = manifest();
            change(&mut list);
            assert!(!list.is_valid(), "{number}");
        }
    }

    #[test]
    fn a_user_for_a_run_is_read_as_it_was_written() {
        let user = PerTaskUser::new(3, "00c0ffee", 401, 450).unwrap();
        let line = "_kinhinrun00c0ffee 401 450 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee\n";
        assert_eq!(user.record(), line);
        assert_eq!(PerTaskUser::parse(3, line), Some(user));
        for bad in [
            "",
            "root 0 0 /var/root",
            "_kinhinrun00c0ffee 0 450 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee",
            "_kinhinrun00c0ffee 501 450 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee",
            "_kinhinrun00c0ffee 401 0 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee",
            "_kinhinrun00c0ffee x 450 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee",
            "_kinhinrun00c0ffee 401 x /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee",
            "_kinhinrun00c0ffee +401 450 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee",
            "_kinhinrun00c0ffee 401 450 /Users/ann",
            "_kinhinrun00c0ffe/ 401 450 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffe/",
            "_kinhinrun00C0FFEE 401 450 /private/var/kinhin-sandbox/runs/_kinhinrun00C0FFEE",
            "_kinhinrun0 401 450 /private/var/kinhin-sandbox/runs/_kinhinrun0",
            "_kinhinrun00c0ffee 401 450 /private/var/kinhin-sandbox/runs/_kinhinrun00c0ffee more",
        ] {
            assert_eq!(PerTaskUser::parse(3, bad), None, "{bad}");
        }
        for slot in [0, 51] {
            assert_eq!(PerTaskUser::parse(slot, line), None);
        }
    }
}
