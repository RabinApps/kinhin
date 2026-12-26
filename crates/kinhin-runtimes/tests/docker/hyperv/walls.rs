//! The rules around a strict VM, for a runtime that is told to try them.

use std::io;
use std::time::Duration;

use kinhin_domain::{IsolationMode, Runtime as _, RuntimeError};
use kinhin_runtimes::{Error, HostInterface};
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use super::{Pc, answer, provision, read, verb};
use crate::fake::{Answer, failure};
use crate::{id, provider, route};

fn lan() -> Vec<HostInterface> {
    let interface = |name: &str, address: [u8; 4], prefix| HostInterface {
        name: name.to_owned(),
        address: address.into(),
        prefix,
    };
    vec![
        interface("vEthernet (Default Switch)", [172, 30, 0, 1], 20),
        interface("Ethernet", [8, 8, 4, 20], 24),
        interface("VPN", [10, 0, 0, 7], 8),
    ]
}

/// A PC that tries strict VMs.
pub fn trying() -> Pc {
    let mut pc = Pc::new();
    pc.settings.tries_strict = true;
    pc.bench.host.interfaces = || Ok(lan());
    pc
}

/// Waits for a VM that is up, of which the PC says `strict`, and whose probe ends like this.
pub async fn wait(pc: &Pc, strict: bool, probe: &Value) -> Result<Option<String>, RuntimeError> {
    let up = json!({ "exit_code": 0, "stdout": "", "stderr": "" });
    let listing = json!({
        "machines": [{ "name": "kinhin-a", "state": "Running", "strict": strict }], "folders": [],
    });
    let answers = [up, listing, probe.clone()].map(|said| Answer::Result(answer(&said)));
    pc.bench.docker.next("-Command", answers);
    let cancel = CancellationToken::new();
    let machines = pc.machines();
    machines
        .await_ready(&id("kinhin-a"), Duration::from_mins(5), &cancel)
        .await
}

pub fn ended(exit_code: i32, stdout: &str) -> Value {
    json!({ "exit_code": exit_code, "stdout": stdout, "stderr": "" })
}

#[tokio::test]
async fn a_strict_vm_gets_the_networks_to_close() {
    let pc = trying();
    provision(&pc, &route(IsolationMode::Strict)).await.unwrap();
    let (_, request) = pc.requests().pop().unwrap();
    assert_eq!(request["strict"], true);
    let blocks: Vec<_> = request["blocks"].as_array().unwrap().iter().collect();
    // 16 reserved ones, of which the VPN has one, and those of the switch and the public network.
    assert_eq!(blocks.len(), 18);
    for block in [
        "10.0.0.0/8",
        "169.254.0.0/16",
        "172.30.0.0/20",
        "8.8.4.0/24",
        "224.0.0.0/4",
    ] {
        assert!(blocks.contains(&&json!(block)), "{block}");
    }
}

#[tokio::test]
async fn a_pc_that_does_not_tell_its_networks_gets_no_strict_vm() {
    let mut pc = trying();
    pc.bench.host.interfaces = || Err(io::Error::other("no luck"));
    let error = provision(&pc, &route(IsolationMode::Strict)).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "isolation: strict firewall: this PC's addresses cannot be read: no luck"
    );
    assert!(pc.requests().is_empty());
    let error = wait(&pc, true, &ended(0, "")).await.unwrap_err();
    assert!(matches!(provider(&error), Error::Firewall(_)));
}

#[tokio::test]
async fn a_strict_vm_is_looked_at_from_inside_before_it_is_ready() {
    let pc = trying();
    let ready = wait(&pc, true, &ended(0, "kinhin-walls-hold")).await;
    assert_eq!(ready.unwrap(), None);
    assert_eq!(pc.verbs(), ["run", "list", "run"]);
    let (_, request) = read(&pc.bench.docker.calls().pop().unwrap());
    let script = super::script_of(&request);
    assert!(
        script.starts_with("$targets = @('8.8.4.20', '10.0.0.7', '172.30.0.1')\n"),
        "{script}"
    );

    let pc = trying();
    wait(&pc, false, &ended(1, "never asked")).await.unwrap();
    assert_eq!(pc.verbs(), ["run", "list"]);
}

#[tokio::test]
async fn a_vm_that_gets_out_is_not_used() {
    for (exit_code, said) in [
        (1, "reached 10.0.0.7 port 445"),
        // Cut off before the end, or ended badly after it.
        (0, "nothing"),
        (1, "kinhin-walls-hold"),
    ] {
        let error = wait(&trying(), true, &ended(exit_code, said)).await.unwrap_err();
        assert_eq!(
            error.to_string(),
            format!("isolation: strict firewall: kinhin-a is not held in: {said}")
        );
    }
}

/// Only the script that makes a VM has the rules, and it connects the VM after them.
#[tokio::test]
async fn the_rules_come_before_the_connection() {
    let pc = trying();
    provision(&pc, &route(IsolationMode::Strict)).await.unwrap();
    let (script, _) = read(&pc.bench.docker.calls().pop().unwrap());
    assert_eq!(verb(&script), "provision");
    let at = |text: &str| script.rfind(text).unwrap();
    assert!(at("{ Add-Walls $adapter }") < at("| Connect-VMNetworkAdapter"));
    assert!(at("| Connect-VMNetworkAdapter") < at("Start-VM"));
}

/// Nobody knows then whether the rules hold.
#[tokio::test]
async fn a_vm_that_cannot_be_looked_at_is_not_used() {
    let up = json!({ "exit_code": 0, "stdout": "", "stderr": "" });
    let listing = json!({
        "machines": [{ "name": "kinhin-a", "state": "Running", "strict": true }], "folders": [],
    });
    for before in [vec![&up], vec![&up, &listing]] {
        let pc = trying();
        let said = before.iter().map(|said| Answer::Result(answer(said)));
        pc.bench
            .docker
            .next("-Command", said.chain([Answer::Result(failure("no luck"))]));
        let (machines, cancel) = (pc.machines(), CancellationToken::new());
        let ready = machines
            .await_ready(&id("kinhin-a"), Duration::from_mins(5), &cancel)
            .await;
        assert!(ready.unwrap_err().to_string().ends_with("no luck"));
    }
}
