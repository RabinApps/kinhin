//! `recipe login` and `recipe logout`. `RecipeCommand+SignIn.swift`.

use std::sync::Arc;

use kinhin_core::command::Command;
use kinhin_daemon::Workshop;
use kinhin_domain::Secret;
use kinhin_features::recipes::{ProServer, RecipeClient, SignIn, visible};
use tokio_util::sync::CancellationToken;

use super::{Person, TOKEN_VARIABLE, server};
use crate::arguments::{LogIn, Site};
use crate::failure::{AUTH, Failure, USAGE};
use crate::output::Output;

pub(super) async fn log_in(
    workshop: &Workshop,
    person: &mut Person,
    asked: &LogIn,
    output: &mut Output,
) -> Result<(), Failure> {
    if !asked.words.is_empty() {
        let text = "recipe login doesn't take a token as an argument, where other programs and your shell's history can see \
                    it. Run it without one to sign in with your browser, or pipe a token in with --token-stdin. If you just \
                    typed a token, replace it";
        return Err(Failure::new(text, USAGE));
    }
    let server = server(asked.site.server.as_deref())?;
    let token = if asked.token_stdin {
        Secret::new(person.prompt.piped().await.unwrap_or_default())
    } else {
        browser_token(workshop, person, &asked.site, &server, output).await?
    };
    if token.expose().is_empty() {
        return Err(Failure::new("no token entered", AUTH));
    }
    // Checked first, so that a token which does not work never replaces one that does.
    let client = RecipeClient::new(server.clone(), token.expose(), Arc::clone(&workshop.redactor))?;
    let account = client.account().await?;
    let words = Some(token.expose().clone());
    // Its answer is always the token: that is not empty, and an interrupt drops this whole future instead, before anything
    // is stored.
    drop(person.prompt.confirmed(words, workshop, output).await);
    let place = workshop
        .store_recipe_token(&server, token)
        .await
        .map_err(|error| Failure::new(format!("the sign-in works but could not be stored: {error}"), AUTH))?;
    output.print(&format!(
        "signed in to {} as {}; token stored in {place}",
        server.origin(),
        visible(&account.caller.name)
    ));
    output.print(if account.workspaces.is_empty() {
        "you belong to no workspace yet"
    } else {
        "workspaces:"
    });
    for workspace in &account.workspaces {
        output.print(&format!("  {}", visible(&workspace.to_string())));
    }
    Ok(())
}

async fn browser_token(
    workshop: &Workshop,
    person: &Person,
    site: &Site,
    server: &ProServer,
    output: &mut Output,
) -> Result<Secret<String>, Failure> {
    let relay = relay(site, server).ok_or_else(|| {
        let text = format!(
            "kinhin doesn't know which Relay signs people in to {}. Name it with --relay URL",
            server.origin()
        );
        Failure::new(text, USAGE)
    })?;
    let sign_in = SignIn::new(relay, Arc::clone(&workshop.redactor))?;
    let request = sign_in.start().await?;
    output.print(&format!(
        "To sign in, open this page and check that it shows the code {}:\n  {}",
        visible(&request.user_code),
        request.page
    ));
    if let Some(browser) = &person.browser {
        let open = Command::new("/usr/bin/open", [request.page.as_str()]);
        // The link is there, so nothing depends on it.
        drop(browser.run(&open, &CancellationToken::new()).await);
    }
    output.print("Waiting for you to approve it there…");
    Ok(sign_in.token(&request).await?)
}

/// The Relay that signs people in to `server`: the one that is named, or the public service's own.
fn relay<'a>(site: &'a Site, server: &ProServer) -> Option<&'a str> {
    let own = server.is_public().then_some(ProServer::PUBLIC_RELAY);
    site.relay.as_deref().or(own)
}

pub(super) async fn log_out(
    workshop: &Workshop,
    person: &Person,
    site: &Site,
    output: &mut Output,
) -> Result<(), Failure> {
    let server = server(site.server.as_deref())?;
    // Before anything is removed, so that a typing mistake changes nothing.
    let sign_in = relay(site, &server).map(|relay| SignIn::new(relay, Arc::clone(&workshop.redactor)));
    let sign_in = sign_in.transpose()?;
    let stored = workshop.take_recipe_token(&server).await;
    let stored = stored.map_err(|error| Failure::new(format!("the token is still stored: {error}"), AUTH))?;
    let origin = server.origin();
    match stored {
        None => output.print(&format!("no token was stored for {origin}")),
        Some(token) => {
            output.print(&format!("removed the token for {origin}"));
            // The copy here is gone either way. Ending the sign-in also stops any other copy.
            end(sign_in, &token, output).await;
        }
    }
    if person.token.is_some() {
        output.warn(&format!(
            "{TOKEN_VARIABLE} is still set, and is used until you unset it"
        ));
    }
    Ok(())
}

/// Ends the sign-in at the Relay, and says so when that did not work.
async fn end(sign_in: Option<SignIn>, token: &Secret<String>, output: &mut Output) {
    let Some(sign_in) = sign_in else {
        output.warn("the sign-in itself stays valid until it runs out; with --relay URL, logout ends it too");
        return;
    };
    match sign_in.sign_out(token.expose()).await {
        Ok(true) => {}
        Ok(false) => output.warn("the Relay didn't know this token as a sign-in, so there was nothing to end there"),
        Err(error) => output.warn(&format!(
            "the sign-in could not be ended at {}, so it stays valid until it runs out: {error}",
            sign_in.relay().origin()
        )),
    }
}
