//! What `kinhin auth` does by itself: the accounts of the config file and their tokens.

use kinhin_config::Account;
use kinhin_core::paths::Platform;
use kinhin_daemon::TokenOwner;
use kinhin_domain::{AccountName, ForgeId};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::CredentialState;

use crate::world::{CONFIG, World};

fn github(name: &str) -> Account {
    Account {
        name: AccountName::new(name).unwrap(),
        forge: ForgeId::GitHub,
        scope: "acme/web".to_owned(),
        instance: None,
        allow_insecure_http: false,
        isolation: None,
        labels: None,
        scale_set: None,
    }
}

#[tokio::test]
async fn a_machine_of_kinhin_relay_needs_its_token() {
    let account = Account {
        forge: ForgeId::KinhinRelay,
        scope: "m-1".to_owned(),
        ..github("relay")
    };
    let mut world = World::empty();
    let refused = world.workshop().0.relay_machine(&account).await.err().unwrap();
    assert_eq!(refused.reason(), "no token is stored for the account 'relay'");
    let token = "a-token-of-this-machine".to_owned();
    world.environment.push(("KINHIN_TOKEN_RELAY", token));
    assert!(world.workshop().0.relay_machine(&account).await.is_ok());
}

#[tokio::test]
async fn an_account_is_added_and_removed_or_nothing_is_changed() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    workshop.add_account(&github("work")).await.unwrap();
    let (config, problem) = workshop.outlined().await;
    let accounts = config.unwrap().accounts;
    assert_eq!(
        accounts.iter().map(|one| one.scope.as_str()).collect::<Vec<_>>(),
        ["acme/api", "acme/web"]
    );
    assert_eq!(problem, None);

    let before = std::fs::read_to_string(world.file("config.yaml")).unwrap();
    let twice = workshop.add_account(&github("work")).await.unwrap_err();
    assert!(twice.reason().contains("work"), "{}", twice.reason());
    workshop.remove_account("nobody").await.unwrap_err();
    assert_eq!(std::fs::read_to_string(world.file("config.yaml")).unwrap(), before);

    workshop.remove_account("work").await.unwrap();
    let names = workshop.outlined().await.0.unwrap().accounts;
    assert_eq!(
        names.iter().map(|one| one.name.to_string()).collect::<Vec<_>>(),
        ["gitea"]
    );
}

/// `kinhin auth add` does not make a config: `kinhin init` does, with all that belongs in it.
#[tokio::test]
async fn an_account_needs_a_config_file() {
    let world = World::empty();
    let (workshop, _) = world.workshop();
    let why = workshop.add_account(&github("work")).await.unwrap_err();
    assert!(why.reason().contains("config not found"), "{}", why.reason());
    assert!(!world.file("config.yaml").exists());
    assert_eq!(workshop.outlined().await, (None, None));
    assert!(!workshop.offers_encryption().await);
}

/// A token can be stored for an account of a config that does not load, so that is what is looked at.
#[tokio::test]
async fn an_invalid_config_still_names_its_accounts() {
    let world = World::empty();
    world.configure(&CONFIG.replace("max_slots: 20", "max_slots: -4"));
    let (workshop, _) = world.workshop();
    let (config, problem) = workshop.outlined().await;
    assert_eq!(config.unwrap().accounts.len(), 1);
    assert!(problem.unwrap().contains("max_slots"));
}

#[tokio::test]
async fn a_token_works_or_the_forge_says_why() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let config = workshop.config().unwrap();
    let account = config.accounts.first().unwrap();
    assert_eq!(workshop.check_token(account).await, Ok(()));
    world.refuse("401: no");
    let why = workshop.check_token(account).await.unwrap_err();
    assert!(why.reason().contains("401: no"), "{}", why.reason());
    let why = workshop.check_token(&github("work")).await.unwrap_err();
    assert!(!why.reason().is_empty());

    let rows = workshop
        .account_tokens(vec![account.clone(), github("work")])
        .await
        .unwrap();
    let states: Vec<_> = rows
        .iter()
        .map(|row| (row.state.clone(), row.problem.clone()))
        .collect();
    assert_eq!(
        states,
        [(CredentialState::Present, None), (CredentialState::Missing, None)]
    );
    let report = workshop.token_report(Some(config)).await.unwrap();
    assert!(report.all_good);
}

/// A store that nobody can open is not an empty one.
#[tokio::test]
async fn a_locked_store_is_an_error() {
    let mut world = World::new();
    world.environment.clear();
    // The Keychain of a Mac, which this build cannot open or does not have.
    world.platform = Platform::MacOs;
    let (workshop, _) = world.workshop();
    let owner = TokenOwner::of(&github("work"));
    workshop.has_token(&owner).await.unwrap_err();
    workshop.remove_token(&owner).await.unwrap_err();
    workshop.verify_tokens().await.unwrap_err();
    let why = workshop.repair_tokens().await.unwrap_err();
    assert!(
        why.reason().starts_with("could not list the stored tokens: "),
        "{}",
        why.reason()
    );
}

/// The daemon stores and removes it, which a command only asks for.
#[tokio::test]
async fn a_command_lets_the_daemon_keep_the_token() {
    let world = World::new();
    let daemon = world.start().await;
    let owner = TokenOwner::of(&github("work"));
    let stored = daemon
        .client
        .credential_set(&owner, SecretText::new("a-token".to_owned()))
        .await;
    assert_eq!(stored.unwrap().unwrap().problem, None);
    assert!(daemon.client.credential_delete(&owner).await.unwrap());
    let bad = daemon
        .client
        .credential_set(&owner, SecretText::new("two words".to_owned()))
        .await;
    bad.unwrap_err();
    daemon.end().await.unwrap();
    daemon_is_gone(&world).await;
}

async fn daemon_is_gone(world: &World) {
    let client = world.terminal().daemon;
    let owner = TokenOwner::of(&github("work"));
    client
        .credential_set(&owner, SecretText::new("a-token".to_owned()))
        .await
        .unwrap_err();
    client.credential_delete(&owner).await.unwrap_err();
}

/// The file is what Linux has. It works on every Unix, so a Mac tries it too.
#[cfg(unix)]
mod in_a_file {
    use kinhin_core::credentials;
    use kinhin_daemon::{TokenKey, Workshop};
    use kinhin_domain::Secret;

    use super::*;

    fn world() -> World {
        let mut world = World::new();
        world.environment.clear();
        world.platform = Platform::Linux;
        world
    }

    fn store(workshop: &Workshop) {
        let store = credentials::open(workshop.credentials.clone()).unwrap();
        store
            .set(
                &credentials::Account::forge(ForgeId::GitHub, &AccountName::new("work").unwrap()),
                &Secret::new("a-secret".to_owned()),
            )
            .unwrap();
    }

    #[tokio::test]
    async fn a_token_is_found_until_it_is_removed() {
        let world = world();
        let (workshop, _) = world.workshop();
        let owner = TokenOwner::of(&github("work"));
        assert_eq!(workshop.has_token(&owner).await, Ok(false));
        store(&workshop);
        assert_eq!(workshop.has_token(&owner).await, Ok(true));
        let repaired = workshop.repair_tokens().await.unwrap();
        assert_eq!(repaired.len(), 1);
        assert_eq!(workshop.verify_tokens().await, Ok(repaired));
        workshop.remove_token(&owner).await.unwrap();
        workshop.remove_token(&owner).await.unwrap();
        assert_eq!(workshop.has_token(&owner).await, Ok(false));
    }

    #[tokio::test]
    async fn the_file_can_be_encrypted_once() {
        let mut world = world();
        // Where the key goes on a machine that cannot seal it.
        let home = world.file("home").display().to_string();
        world.environment.push(("HOME", home));
        let (workshop, _) = world.workshop();
        assert!(workshop.offers_encryption().await);
        // A machine that can seal the key does that.
        let key = workshop.encrypt_tokens().await.unwrap();
        assert!(
            [
                TokenKey::Sealed,
                TokenKey::File(world.file("home/.config/kinhin/token-key"))
            ]
            .contains(&key),
            "{key:?}"
        );
        assert!(!workshop.offers_encryption().await);
        let owner = TokenOwner::of(&github("work"));
        store(&workshop);
        assert_eq!(workshop.has_token(&owner).await, Ok(true));
        let secret = std::fs::read_dir(workshop.paths.support()).unwrap().any(|file| {
            std::fs::read(file.unwrap().path()).is_ok_and(|bytes| bytes.windows(8).any(|part| part == b"a-secret"))
        });
        assert!(!secret);
    }

    #[tokio::test]
    async fn a_file_that_cannot_be_read_says_why() {
        let world = world();
        let (workshop, _) = world.workshop();
        store(&workshop);
        for file in std::fs::read_dir(workshop.paths.support()).unwrap() {
            let path = file.unwrap().path();
            if path.is_file() && !path.ends_with("config.yaml") {
                std::fs::write(path, "{no").unwrap();
            }
        }
        let owner = TokenOwner::of(&github("work"));
        workshop.has_token(&owner).await.unwrap_err();
        workshop.repair_tokens().await.unwrap_err();
        let rows = workshop.account_tokens(vec![github("work")]).await.unwrap();
        assert!(rows.first().unwrap().problem.is_some());
    }
}

/// The Credential Manager encrypts by itself, and no test may touch it.
#[cfg(windows)]
#[tokio::test]
async fn windows_encrypts_by_itself() {
    let world = World::new();
    let (workshop, _) = world.workshop();
    let why = workshop.encrypt_tokens().await.unwrap_err();
    assert!(why.reason().contains("encrypts by itself"));
}
