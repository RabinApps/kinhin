//! Signing in with a browser. The daemon keeps the code of the device and the token to itself: a client only shows the code
//! for the person, and asks how it goes.

use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use kinhin_core::log::Log;
use kinhin_domain::Redactor;
use kinhin_features::recipes::{ProServer, RecipeClient, SignIn, SignInRequest, visible};
use kinhin_schema::rpc::{LibrarySignInReply, LibrarySignInState, LibrarySignInStatusReply, LibrarySignOutReply};
use tokio_util::sync::CancellationToken;

use super::content::number;
use crate::{RecipeTrouble, Workshop};

/// The sign-in that goes on, if any, and how the last one ended. A clone is another handle.
#[derive(Clone)]
pub(crate) struct SignIns(Arc<Mutex<Progress>>);

struct Progress {
    state: LibrarySignInState,
    problem: Option<String>,
    /// Ends the one that goes on.
    cancel: CancellationToken,
}

impl SignIns {
    pub(crate) fn new() -> Self {
        Self(Arc::new(Mutex::new(Progress {
            state: LibrarySignInState::Idle,
            problem: None,
            cancel: CancellationToken::new(),
        })))
    }

    fn progress(&self) -> MutexGuard<'_, Progress> {
        self.0.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Asks for a code and waits in the background until the person approves it. One that went on before ends, and so does
    /// this one with `stop`.
    pub(crate) async fn start(
        &self,
        workshop: &Workshop,
        stop: &CancellationToken,
    ) -> Result<LibrarySignInReply, RecipeTrouble> {
        let server = workshop.library_server()?;
        let sign_in = SignIn::new(&workshop.library.relay, Arc::clone(&workshop.redactor))?;
        let request = sign_in.start().await?;
        let reply = LibrarySignInReply {
            code: visible(&request.user_code),
            page: request.page.to_string(),
            seconds: number(request.lasts.as_secs()),
        };
        let cancel = stop.child_token();
        self.turn_to(LibrarySignInState::Waiting, cancel.clone());
        tokio::spawn(self.clone().follow(workshop.clone(), server, sign_in, request, cancel));
        Ok(reply)
    }

    async fn follow(
        self,
        workshop: Workshop,
        server: ProServer,
        sign_in: SignIn,
        request: SignInRequest,
        cancel: CancellationToken,
    ) {
        let work = workshop.finish_sign_in(&server, &sign_in, &request);
        let Some(result) = cancel.run_until_cancelled(work).await else {
            return;
        };
        let mut progress = self.progress();
        // Nobody asks about one that was replaced just now.
        let is_wanted = !cancel.is_cancelled();
        is_wanted.then(|| {
            progress.state = tell(&result, &workshop.log);
            progress.problem = result.err().map(|error| workshop.redactor.redact(&error.to_string()));
        });
    }

    pub(crate) fn status(&self) -> LibrarySignInStatusReply {
        let progress = self.progress();
        LibrarySignInStatusReply {
            problem: progress.problem.clone(),
            state: progress.state.clone(),
        }
    }

    pub(crate) fn cancel(&self) {
        self.turn_to(LibrarySignInState::Idle, CancellationToken::new());
    }

    fn turn_to(&self, state: LibrarySignInState, cancel: CancellationToken) {
        let mut progress = self.progress();
        progress.cancel.cancel();
        *progress = Progress {
            state,
            problem: None,
            cancel,
        };
    }
}

fn tell(result: &Result<(), RecipeTrouble>, log: &Log) -> LibrarySignInState {
    match result {
        Ok(()) => {
            log.info("library", "signed in to Kinhin Pro");
            LibrarySignInState::SignedIn
        }
        Err(error) => {
            log.warn("library", &format!("the sign-in to Kinhin Pro failed: {error}"));
            LibrarySignInState::Failed
        }
    }
}

impl Workshop {
    async fn finish_sign_in(
        &self,
        server: &ProServer,
        sign_in: &SignIn,
        request: &SignInRequest,
    ) -> Result<(), RecipeTrouble> {
        let token = sign_in.token(request).await?;
        // Checked first, so that a token which does not work never replaces one that does.
        RecipeClient::check_token(server.clone(), token.expose(), Arc::clone(&self.redactor)).await?;
        self.store_recipe_token(server, token).await.map(drop)
    }

    /// Forgets the token here and ends the sign-in at the Relay. The answer says when only the first was possible.
    pub(crate) async fn sign_out_of_library(&self) -> Result<LibrarySignOutReply, RecipeTrouble> {
        let server = self.library_server()?;
        let sign_in = SignIn::new(&self.library.relay, Arc::clone(&self.redactor))?;
        let Some(token) = self.take_recipe_token(&server).await? else {
            return Ok(LibrarySignOutReply { warning: None });
        };
        let ended = sign_in.sign_out(token.expose()).await;
        Ok(LibrarySignOutReply {
            warning: ended.err().map(|error| {
                format!("you are signed out here, but the sign-in stays valid until it runs out: {error}")
            }),
        })
    }
}
