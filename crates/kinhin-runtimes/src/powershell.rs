//! How scripts get into Windows PowerShell 5.1, on this PC and in its guests.

use base64::Engine;
use base64::prelude::BASE64_STANDARD;
use kinhin_domain::Secret;

/// The options before the text of a command. No profile of a user changes what the script does.
pub(crate) const OPTIONS: [&str; 6] = [
    "-NoLogo",
    "-NoProfile",
    "-NonInteractive",
    "-ExecutionPolicy",
    "Bypass",
    "-Command",
];

/// Runs the script that standard input has as base64. PowerShell hands over standard input as lines of text in the code
/// page of the console, which would change any other letter than those of ASCII, and with `-Command -` it would run
/// line by line, without stopping at an error. An `exit` or an error of the script is that of the command.
pub(crate) const RUN_INPUT: &str =
    "& ([ScriptBlock]::Create([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(-join $input))))";

/// Runs the script in the first line of standard input with the JSON in the second one, both as base64. So no value needs
/// quoting, and no secret is in the text of a script, which Windows can log.
pub(crate) const RUN_REQUEST: &str = "$lines = @($input); \
    $read = { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($args[0])) }; \
    try { & ([ScriptBlock]::Create((& $read $lines[0]))) ((& $read $lines[1]) | ConvertFrom-Json) } \
    catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }";

/// What runs `script`, text in UTF-8, and its standard input. For a container it goes after `docker exec -i <name>`.
#[must_use]
pub fn powershell(script: &[u8]) -> ([&'static str; 8], Secret<Vec<u8>>) {
    let [logo, profile, interactive, policy, bypass, command] = OPTIONS;
    let shell = [
        "powershell",
        logo,
        profile,
        interactive,
        policy,
        bypass,
        command,
        RUN_INPUT,
    ];
    (shell, Secret::new(encode(script).into_bytes()))
}

/// `text` as PowerShell reads it here.
pub(crate) fn encode(text: impl AsRef<[u8]>) -> String {
    BASE64_STANDARD.encode(text)
}
