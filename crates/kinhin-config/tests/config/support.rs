//! A machine that exists only in the tests, and tables of configs.

use std::io;

use kinhin_config::{CaFileError, Config, ConfigError, Facts, FileId, HostProbe, Loaded, load};
use kinhin_domain::{HostArch, HostFacts, HostOs, InstanceNaming, OsVersion};

/// A disk with a few files on it, some with two names.
#[derive(Default)]
pub struct Disk {
    /// Each name with the number of its file.
    pub files: &'static [(&'static str, u64)],
    /// Each link with where it leads. What is below a link is found too.
    pub links: &'static [(&'static str, &'static str)],
}

impl HostProbe for Disk {
    fn is_time_zone(&self, name: &str) -> bool {
        ["Europe/London", "America/New_York", "UTC"].contains(&name)
    }

    fn check_ca_file(&self, path: &str) -> Result<(), CaFileError> {
        match path {
            "/certs/ca.pem" | "/home/me/ca.pem" => Ok(()),
            "/certs/empty.pem" => Err(CaFileError::NoCertificates(path.to_owned())),
            "/certs/broken.pem" => Err(CaFileError::InvalidCertificate(path.to_owned())),
            _ => Err(CaFileError::Unreadable {
                path: path.to_owned(),
                source: io::Error::from(io::ErrorKind::NotFound),
            }),
        }
    }

    fn file_id(&self, path: &str) -> Option<FileId> {
        let file = self.files.iter().find(|(name, _)| *name == path)?.1;
        Some(FileId { device: 1, file })
    }

    fn resolve_links(&self, path: &str) -> String {
        let below = |(link, target): &(&str, &str)| Some(format!("{target}{}", path.strip_prefix(link)?));
        self.links.iter().find_map(below).unwrap_or_else(|| path.to_owned())
    }
}

pub fn host(os: HostOs) -> HostFacts {
    HostFacts {
        os,
        arch: HostArch::Arm64,
        memory_gb: 32,
        os_version: OsVersion {
            major: 26,
            minor: 0,
            patch: 0,
        },
    }
}

/// Loads `text` for a host with this system and disk.
pub fn load_with(text: &str, os: HostOs, disk: &Disk) -> Result<Loaded, ConfigError> {
    let (home, support_directory) = match os {
        HostOs::MacOs => ("/Users/me", "/Users/me/Library/Application Support/Kinhin"),
        HostOs::Linux | HostOs::Windows => ("/home/me", "/home/me/.local/share/kinhin"),
    };
    let facts = Facts {
        host: host(os),
        naming: &InstanceNaming::default(),
        home,
        support_directory,
        time_zone: "Europe/Paris",
        probe: disk,
    };
    load(text, &facts)
}

/// The config in `text` on a Mac, or the error as the user reads it.
pub fn read(text: &str) -> Result<Config, String> {
    read_on(text, HostOs::MacOs)
}

pub fn read_on(text: &str, os: HostOs) -> Result<Config, String> {
    let loaded = load_with(text, os, &Disk::default());
    loaded.map(|loaded| loaded.config).map_err(|error| error.to_string())
}

/// The config in `text`, which has to load on a Mac.
pub fn config(text: &str) -> Config {
    read(text).unwrap_or_else(|error| panic!("{error}\n{text}"))
}

/// Checks that each config is refused on a Mac with exactly this text, which `config: ` comes before.
pub fn assert_refused(cases: &[(&str, &str)]) {
    assert_refused_on(HostOs::MacOs, cases);
}

/// Checks that each config is refused on `os` with exactly this text, which `config: ` comes before.
pub fn assert_refused_on(os: HostOs, cases: &[(&str, &str)]) {
    for (text, expected) in cases {
        let error = read_on(text, os).err();
        assert_eq!(error.as_deref(), Some(&*format!("config: {expected}")), "{text}");
    }
}

/// Checks that each config loads on a Mac.
pub fn assert_loads(texts: &[&str]) {
    for text in texts {
        config(text);
    }
}

pub fn texts(texts: &[&str]) -> Vec<String> {
    texts.iter().map(|&text| text.to_owned()).collect()
}

/// A few lines of YAML that stand for ten to the power of `levels` items. The keys and anchors are `name` and a number.
pub fn alias_bomb(name: &str, levels: usize) -> String {
    let line = |level: usize| {
        let item = level
            .checked_sub(1)
            .map_or("x".to_owned(), |below| format!("*{name}{below}"));
        format!("{name}{level}: &{name}{level} [{}]\n", vec![item; 10].join(", "))
    };
    (0..levels).map(line).collect()
}
