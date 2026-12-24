//! The network firewall of a strict Docker container. Ported from `GuestFirewall.swift` and `StrictKernelSurface.swift`.
//!
//! The container reaches the public internet, and not this machine, the LAN or any other private range (`firewall/main.go`
//! has the rules). A short-lived helper container that joins its network namespace loads them. The container is then
//! probed from inside, and one that they do not hold in is not used.

mod image;

pub(crate) use image::HelperImage;
pub use image::firewall_image;

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{InstanceId, RuntimeError};
use tokio_util::sync::CancellationToken;

use crate::tool::Tool;
use crate::{Error, Host, HostInterface};

/// Where a strict container resolves names: the usual resolvers (the gateway, the LAN's) are blocked.
const RESOLVERS: [&str; 2] = ["1.1.1.1", "1.0.0.1"];
/// What the probe prints when the rules refused every address.
const PROBE_MARKER: &str = "kinhin-firewall-holds";
/// How many of this machine's networks are blocked at most.
const MAXIMUM_BLOCKS: usize = 32;
/// How many of this machine's addresses the probe tries besides the gateway.
const MAXIMUM_PROBED: usize = 4;
/// How long loading the rules and the probe may take, each.
const TIMEOUT: Duration = Duration::from_mins(1);
/// How interfaces that only containers use are named.
const VIRTUAL: [&str; 4] = ["bridge", "docker", "br-", "veth"];

/// The `run` flags of a strict container.
pub(crate) fn run_flags<'a>() -> impl Iterator<Item = &'a str> {
    RESOLVERS.into_iter().flat_map(|resolver| ["--dns", resolver])
}

/// Loads the rules into the running container `id`, then probes it. When this fails, nothing may run in the container and
/// the caller has to remove it.
pub(crate) async fn enforce(
    tool: &Tool,
    image: &HelperImage,
    host: &Host,
    id: &InstanceId,
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let interfaces = (host.interfaces)().unwrap_or_else(|error| {
        let text = format!("this machine's addresses cannot be read, so only the private ranges are blocked: {error}");
        tool.services().log.warn("firewall", &text);
        Vec::new()
    });
    apply(tool, image, host, id, &interfaces, cancel).await?;
    probe(tool, id, &interfaces, cancel).await
}

async fn apply(
    tool: &Tool,
    image: &HelperImage,
    host: &Host,
    id: &InstanceId,
    interfaces: &[HostInterface],
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let tag = image.ensure(tool, host, cancel).await?;
    let network = format!("container:{id}");
    let flags = [
        "run",
        "--rm",
        "--pull",
        "never",
        "--network",
        &network,
        "--cap-drop",
        "ALL",
        "--cap-add",
        "NET_ADMIN",
        "--read-only",
        "--security-opt",
        "no-new-privileges",
        &tag,
        "apply",
    ];
    let arguments = flags.into_iter().map(str::to_owned).chain(blocks(interfaces));
    let result = tool.run(&tool.command(arguments, TIMEOUT), cancel).await?;
    if result.succeeded() {
        return Ok(());
    }
    let excerpt = tool.excerpt(&result);
    Err(Error::Firewall(format!("loading the rules into {id} failed: {excerpt}")).into())
}

async fn probe(
    tool: &Tool,
    id: &InstanceId,
    interfaces: &[HostInterface],
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let script = probe_script(&probe_targets(interfaces));
    let command = tool.command(["exec", id.as_str(), "/bin/bash", "-c", &script], TIMEOUT);
    let result = tool.run(&command, cancel).await?;
    if result.succeeded() && result.output_lines().any(|line| line == PROBE_MARKER) {
        return Ok(());
    }
    let said = format!("{}{}", result.stdout, result.stderr);
    let detail = tool.services().redactor.tail(said.trim(), 300);
    Err(Error::Firewall(format!("{id} is not held in: {detail}")).into())
}

/// The networks this machine is on, whatever range they use: a public one is not covered by the private ranges.
fn blocks(interfaces: &[HostInterface]) -> impl Iterator<Item = String> {
    let networks: BTreeSet<String> = interfaces.iter().map(HostInterface::network).collect();
    networks.into_iter().take(MAXIMUM_BLOCKS)
}

/// A few of this machine's own addresses, its LAN interfaces before container bridges.
fn probe_targets(interfaces: &[HostInterface]) -> Vec<String> {
    let mut ordered: Vec<_> = interfaces
        .iter()
        .map(|interface| {
            let is_virtual = VIRTUAL.iter().any(|prefix| interface.name.starts_with(prefix));
            (is_virtual, &interface.name, interface.address.to_string())
        })
        .collect();
    ordered.sort();
    let addresses = ordered.into_iter().map(|(_, _, address)| address);
    addresses.take(MAXIMUM_PROBED).collect()
}

/// Connects to the gateway and `targets` from inside. Only the answer the rules give passes: a connection, a refusal and
/// silence each mean that the packet got out. The seccomp profile is checked first.
fn probe_script(targets: &[String]) -> String {
    let (check, targets) = (seccomp_check("/proc"), targets.join(" "));
    format!(
        r#"export LC_ALL=C
{check}
hop=
while read -r _ destination next _; do
  if [ "$destination" = 00000000 ]; then hop=$next; break; fi
done < /proc/net/route
[ ${{#hop}} -eq 8 ] || {{ echo "no default gateway to probe"; exit 1; }}
gateway=$(printf '%d.%d.%d.%d' "0x${{hop:6:2}}" "0x${{hop:4:2}}" "0x${{hop:2:2}}" "0x${{hop:0:2}}")
for address in "$gateway" {targets}; do
  if answer=$(timeout 5 bash -c "exec 3<>/dev/tcp/$address/9" 2>&1); then
    echo "reached $address"; exit 1
  fi
  case $answer in
    *"No route to host"*) ;;
    *) echo "not blocked: $address: ${{answer:-no answer}}"; exit 1 ;;
  esac
done
echo {PROBE_MARKER}"#
    )
}

/// Shell lines that end the probe when the daemon applies no seccomp profile. The profile keeps a job away from the parts
/// of the kernel where bugs keep turning up, and the firewall's rules live in that kernel. `proc` is for tests.
fn seccomp_check(proc: &str) -> String {
    format!(
        r#"seccomp=
while read -r key value; do
  if [ "$key" = Seccomp: ]; then seccomp=$value; fi
done < {proc}/self/status
[ "$seccomp" = 2 ] || {{ echo "the Docker daemon applies no seccomp profile (mode ${{seccomp:-unknown}}); remove seccomp-profile: unconfined from its settings"; exit 1; }}"#
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    fn interface(name: &str, address: [u8; 4], prefix: u32) -> HostInterface {
        HostInterface {
            name: name.to_owned(),
            address: address.into(),
            prefix,
        }
    }

    #[test]
    fn lan_addresses_are_probed_before_container_bridges() {
        let interfaces = [
            interface("bridge100", [192, 168, 64, 1], 24),
            interface("veth1", [10, 9, 9, 9], 32),
            interface("en1", [10, 0, 0, 9], 24),
            interface("en0", [203, 0, 113, 20], 28),
            interface("en0", [10, 0, 0, 3], 24),
            interface("docker0", [172, 17, 0, 1], 16),
        ];
        assert_eq!(
            probe_targets(&interfaces),
            ["10.0.0.3", "203.0.113.20", "10.0.0.9", "192.168.64.1"]
        );
    }

    #[test]
    fn each_network_is_blocked_once_and_at_most_32() {
        let twice = [
            interface("b", [192, 168, 64, 1], 24),
            interface("a", [192, 168, 64, 7], 24),
            interface("c", [10, 0, 0, 1], 8),
        ];
        assert_eq!(blocks(&twice).collect::<Vec<_>>(), ["10.0.0.0/8", "192.168.64.0/24"]);
        let many: Vec<_> = (0..40).map(|n| interface("x", [10, n, 0, 1], 24)).collect();
        assert_eq!(blocks(&many).count(), 32);
    }

    // The heredoc in GuestFirewall.probeScript, which another engine must be able to compare byte by byte.
    #[test]
    fn the_probe_tries_the_gateway_and_then_the_targets() {
        let script = probe_script(&["203.0.113.20".to_owned(), "192.168.64.1".to_owned()]);
        assert!(script.starts_with("export LC_ALL=C\nseccomp=\nwhile read -r key value; do\n"));
        assert!(script.contains("done < /proc/self/status\n"));
        assert!(script.contains("[ ${#hop} -eq 8 ] || { echo \"no default gateway to probe\"; exit 1; }\n"));
        assert!(script.contains("\nfor address in \"$gateway\" 203.0.113.20 192.168.64.1; do\n"));
        assert!(script.ends_with("\ndone\necho kinhin-firewall-holds"));
    }

    /// `StrictKernelSurfaceTests.testTheCheckRefusesADockerDaemonWithoutSeccomp`, with the bash of this machine.
    #[cfg(unix)]
    #[test]
    fn the_check_refuses_a_daemon_without_seccomp() {
        let proc = tempfile::tempdir().unwrap();
        std::fs::create_dir(proc.path().join("self")).unwrap();
        for (status, passes) in [
            ("Name:\tbash\nSeccomp:\t2\nSeccomp_filters:\t1\n", true),
            ("Name:\tbash\nSeccomp:\t0\nSeccomp_filters:\t0\n", false),
            ("Name:\tbash\n", false),
        ] {
            std::fs::write(proc.path().join("self/status"), status).unwrap();
            let script = format!("{}\necho passed", seccomp_check(proc.path().to_str().unwrap()));
            let output = std::process::Command::new("bash")
                .args(["-c", &script])
                .output()
                .unwrap();
            let said = String::from_utf8(output.stdout).unwrap();
            assert_eq!(output.status.success(), passes, "{said}");
            assert_eq!(said == "passed\n", passes, "{said}");
            assert_eq!(said.contains("no seccomp profile"), !passes, "{said}");
        }
    }
}
