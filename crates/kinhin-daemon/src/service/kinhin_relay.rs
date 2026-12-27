//! What `kinhin auth relay` and `kinhin relay` do by themselves: they talk to a Relay server, not to a daemon.

use std::sync::Arc;

use kinhin_config::Account;
use kinhin_forges::relay::{DeviceSignIn, RelayCredentials, RelayMachine, RelayServer};
use kinhin_forges::{ForgeHttp, Services, SystemPacer};

use crate::{Refusal, Workshop};

impl Workshop {
    /// Signs this machine in to `server`.
    ///
    /// # Errors
    /// When the HTTP client cannot be made.
    pub fn relay_sign_in(&self, server: RelayServer) -> Result<DeviceSignIn, Refusal> {
        self.relay_http().map(|http| DeviceSignIn::new(http, server, self.host))
    }

    /// The machine of `account` at its server, with the token that is stored for it.
    ///
    /// # Errors
    /// When there is no such token, or the account cannot be right.
    pub async fn relay_machine(&self, account: &Account) -> Result<RelayMachine, Refusal> {
        let token = self.stored_token(account.forge, &account.name).await?;
        let server = RelayServer::new(
            account.instance.as_deref(),
            account.allow_insecure_http,
            &*self.redactor,
        );
        let credentials = server.and_then(|server| RelayCredentials::new(server, &account.scope, token));
        let credentials = credentials.map_err(Refusal::from);
        credentials.and_then(|credentials| self.relay_http().map(|http| RelayMachine::new(http, credentials)))
    }

    fn relay_http(&self) -> Result<ForgeHttp, Refusal> {
        let http = ForgeHttp::new(Services {
            redactor: Arc::clone(&self.redactor),
            clock: Arc::clone(&self.clock),
            pacer: Arc::new(SystemPacer),
            log: self.log.clone(),
        });
        http.map_err(Refusal::from)
    }
}
