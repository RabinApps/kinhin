//! Against a real server: `GITEA_URL=http://127.0.0.1:3000 GITEA_TOKEN=… GITEA_SCOPE=owner/name cargo test -p kinhin-forges
//! --test gitea -- --ignored --nocapture`, with `GITEA_SERVER=forgejo` for a Forgejo. It changes nothing on the server.

use std::env;

use kinhin_domain::{Forge as _, Secret};
use kinhin_forges::gitea::{GiteaCredentials, GiteaForge, GiteaServer};

use crate::{Rig, settings};

#[tokio::test]
#[ignore = "needs a Gitea or Forgejo server"]
async fn a_real_server_answers_every_question() {
    let variable = |name| env::var(name).unwrap_or_else(|_| panic!("set {name}"));
    let (url, scope) = (variable("GITEA_URL"), variable("GITEA_SCOPE"));
    let is_forgejo = env::var("GITEA_SERVER").is_ok_and(|server| server == "forgejo");
    let server = if is_forgejo {
        GiteaServer::Forgejo
    } else {
        GiteaServer::Gitea
    };
    let rig = Rig::new();
    let credentials = || {
        let token = Secret::new(variable("GITEA_TOKEN"));
        let redactor = &*rig.services.redactor;
        GiteaCredentials::new(server, token, scope.clone(), &url, false, redactor).unwrap()
    };

    let client = rig.client_with(credentials());
    println!("version: {}", client.server_version().await.unwrap());
    println!("repositories: {:?}", client.list_repositories().await.unwrap());
    if scope.contains('/') {
        println!("files: {:?}", client.repository_paths(&scope, None).await.unwrap());
        for git_ref in ["main", "feature/x"] {
            let paths = client.repository_paths(&scope, Some(git_ref)).await;
            println!("files at {git_ref}: {:?}", paths.map_err(|error| error.to_string()));
            let file = client
                .repository_file(&scope, Some(git_ref), "README.md", 16 * 1024)
                .await;
            println!("README.md at {git_ref}: {:?}", file.map_err(|error| error.to_string()));
        }
    }

    let forge = GiteaForge::connect(client, settings(0)).await.unwrap();
    assert!(!forge.mint_registration_token().await.unwrap().expose().is_empty());
    println!("runners are held to one job: {:?}", forge.runners_limited_to_one_job());
    println!("runners: {:?}", forge.runners().await.unwrap());
    println!(
        "activity without a runner list: {:?}",
        forge.unlisted_runner_activity(true).await.unwrap()
    );
    println!(
        "queued: {:#?}",
        forge.queued_jobs().await.map_err(|error| error.to_string())
    );
    println!(
        "running: {:#?}",
        forge.running_jobs().await.map_err(|error| error.to_string())
    );
    println!("log: {:#?}", rig.log());
}
