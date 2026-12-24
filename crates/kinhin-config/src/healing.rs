//! `healing:`: what kinhin repairs, and whom it asks.

use crate::error::Result;
use crate::text::trim_spaces;
use crate::url::Url;
use crate::value::{choose, within};
use crate::written;

choice! {
    /// Which repairs run without asking.
    pub enum AutoMode {
        /// Those that can do no harm.
        Safe = "safe",
        /// None.
        None = "none",
    }
}

choice! {
    /// What is asked about a problem that no rule covers.
    pub enum AiMode {
        /// Apple Intelligence, where the Mac has it.
        Auto = "auto",
        /// Nothing.
        Off = "off",
        /// Ollama, as [`Ollama`] says.
        Ollama = "ollama",
    }
}

choice! {
    /// What happens to the instances of a fleet without work.
    pub enum IdleReclaim {
        /// They are removed.
        Auto = "auto",
        /// They are removed once the user agrees.
        Approval = "approval",
        /// They stay.
        Off = "off",
    }
}

/// `healing:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Healing {
    /// `healing.enabled`.
    pub enabled: bool,
    /// `healing.auto`.
    pub auto: AutoMode,
    /// `healing.ai`.
    pub ai: AiMode,
    /// `healing.max_attempts`: tries of one repair for one problem.
    pub max_attempts: i64,
    /// `healing.ollama`, with [`AiMode::Ollama`] only.
    pub ollama: Option<Ollama>,
    /// `healing.idle_reclaim`.
    pub idle_reclaim: IdleReclaim,
    /// `healing.idle_grace`: seconds the fleet has to be without work before that.
    pub idle_grace: i64,
}

/// `healing.ollama:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Ollama {
    /// `host`: the URL of its server.
    pub host: String,
    /// `model`: the language model.
    pub model: String,
    /// `fast_model`: a small model that is asked first, if any.
    pub fast_model: Option<String>,
    /// `keep_alive`: how long the models stay loaded, as Ollama writes it.
    pub keep_alive: String,
}

impl Default for Healing {
    fn default() -> Self {
        Self {
            enabled: true,
            auto: AutoMode::Safe,
            ai: AiMode::Auto,
            max_attempts: 3,
            ollama: None,
            idle_reclaim: IdleReclaim::Auto,
            idle_grace: 600,
        }
    }
}

/// Reads `healing:`. `host_noun` is what errors call this machine.
pub(crate) fn read(written: Option<&written::Healing>, host_noun: &str) -> Result<Healing> {
    let default = Healing::default();
    let Some(written) = written else { return Ok(default) };
    let auto = written.auto.as_deref();
    let auto = auto
        .map(|raw| choose(raw, "healing.auto", "safe or none"))
        .transpose()?;
    let ai = written.ai.as_deref();
    let ai = ai
        .map(|raw| choose(raw, "healing.ai", "auto, off or ollama"))
        .transpose()?
        .unwrap_or(default.ai);
    let max_attempts = within(written.max_attempts, &(1..=10), "healing.max_attempts", "")?;
    let idle_reclaim = written.idle_reclaim.as_deref();
    let idle_reclaim = idle_reclaim
        .map(|raw| choose(raw, "healing.idle_reclaim", "auto, approval or off"))
        .transpose()?;
    let idle_grace = within(written.idle_grace, &(60..=86_400), "healing.idle_grace", " seconds")?;
    let ollama = match (&written.ollama, ai) {
        (Some(ollama), AiMode::Ollama) => Some(read_ollama(ollama, host_noun)?),
        (None, AiMode::Ollama) => invalid!("healing.ai: ollama needs a healing.ollama block with a model"),
        (Some(_), _) => invalid!("healing.ollama is only used with healing.ai: ollama"),
        (None, _) => None,
    };
    Ok(Healing {
        enabled: written.enabled.unwrap_or(default.enabled),
        auto: auto.unwrap_or(default.auto),
        ai,
        max_attempts: max_attempts.unwrap_or(default.max_attempts),
        ollama,
        idle_reclaim: idle_reclaim.unwrap_or(default.idle_reclaim),
        idle_grace: idle_grace.unwrap_or(default.idle_grace),
    })
}

fn read_ollama(written: &written::Ollama, host_noun: &str) -> Result<Ollama> {
    let model = written.model.as_deref().map(trim_spaces).unwrap_or_default();
    if model.is_empty() {
        invalid!("healing.ollama.model is required with healing.ai: ollama");
    }
    let host = written.host.as_deref().unwrap_or("http://127.0.0.1:11434");
    check_host(host, host_noun)?;
    let fast_model = written.fast_model.as_deref().map(trim_spaces);
    if fast_model == Some("") {
        invalid!("healing.ollama.fast_model is empty; remove it to use the LLM alone");
    }
    if fast_model == Some(model) {
        invalid!("healing.ollama.fast_model must be a different model from healing.ollama.model");
    }
    let keep_alive = written.keep_alive.as_deref().map_or("30m", trim_spaces);
    if keep_alive.is_empty() {
        invalid!("healing.ollama.keep_alive is empty; use a duration such as 30m, or 0");
    }
    Ok(Ollama {
        host: host.to_owned(),
        model: model.to_owned(),
        fast_model: fast_model.map(str::to_owned),
        keep_alive: keep_alive.to_owned(),
    })
}

/// Logs are sent there, so they may only cross a network encrypted.
fn check_host(host: &str, host_noun: &str) -> Result<()> {
    let Some(url) = Url::parse(host).filter(|url| url.is_http() || url.is_https()) else {
        invalid!("healing.ollama.host must be an http or https URL, got '{host}'");
    };
    if url.has_user {
        invalid!("healing.ollama.host must not contain a user name or password");
    }
    if !url.is_https() && !url.is_loopback() {
        invalid!("healing.ollama.host must use https unless it is this {host_noun} (localhost, 127.0.0.1 or ::1)");
    }
    Ok(())
}
