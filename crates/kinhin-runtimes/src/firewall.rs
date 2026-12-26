//! The network firewall of a strict container. Ported from `GuestFirewall.swift` and `StrictKernelSurface.swift`.
//!
//! The container reaches the public internet, and not this machine, the LAN or any other private range (`firewall/main.go`
//! has the rules). In Docker a short-lived helper container that joins its network namespace loads them. An Apple container
//! has a virtual machine of its own, whose init image loads them before anything else starts. Either way the container is
//! then probed from inside, and one that they do not hold in is not used.

mod build_failure;
mod image;
mod init_image;
mod kernel;

pub use build_failure::build_failure;
pub(crate) use image::FirewallImages;
pub use image::{firewall_image, firewall_init_image};
pub(crate) use init_image::reference as init_image;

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
const VIRTUAL: [&str; 5] = ["bridge", "docker", "br-", "veth", "vEthernet"];

/// The `run` flags that every strict container has.
pub(crate) fn run_flags<'a>() -> impl Iterator<Item = &'a str> {
    RESOLVERS.into_iter().flat_map(|resolver| ["--dns", resolver])
}

/// The `run` flags of a strict Apple container: the init image that loads the rules, this machine's networks for it to
/// block, and what turns off the parts of the kernel that a job is kept away from.
pub(crate) async fn init_flags(
    tool: &Tool,
    images: &FirewallImages,
    host: &Host,
    cancel: &CancellationToken,
) -> Result<Vec<String>, RuntimeError> {
    let blocks: Vec<_> = blocks(&interfaces(tool, host)).collect();
    let mut flags = vec!["--init-image".to_owned(), images.init(tool, host, cancel).await?];
    if !blocks.is_empty() {
        flags.extend(["--kernel-arg".to_owned(), format!("kinhin_block={}", blocks.join(","))]);
    }
    flags.extend(kernel::arguments());
    flags.extend(run_flags().map(str::to_owned));
    Ok(flags)
}

/// Checks from inside the running Apple container `id` that its rules and the limits of its kernel are in force. When this
/// fails, nothing may run in the container and the caller has to remove it.
pub(crate) async fn check_init(
    tool: &Tool,
    host: &Host,
    id: &InstanceId,
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    probe(
        tool,
        id,
        &interfaces(tool, host),
        &kernel::settings_check("/proc"),
        cancel,
    )
    .await
}

/// This machine's interfaces. When they cannot be read, the private ranges are still blocked.
fn interfaces(tool: &Tool, host: &Host) -> Vec<HostInterface> {
    (host.interfaces)().unwrap_or_else(|error| {
        let text = format!("this machine's addresses cannot be read, so only the private ranges are blocked: {error}");
        tool.services().log.warn("firewall", &text);
        Vec::new()
    })
}

/// Loads the rules into the running Docker container `id`, then probes it. When this fails, nothing may run in the container and
/// the caller has to remove it.
pub(crate) async fn enforce(
    tool: &Tool,
    images: &FirewallImages,
    host: &Host,
    id: &InstanceId,
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let interfaces = interfaces(tool, host);
    apply(tool, images, host, id, &interfaces, cancel).await?;
    probe(tool, id, &interfaces, &kernel::seccomp_check("/proc"), cancel).await
}

async fn apply(
    tool: &Tool,
    images: &FirewallImages,
    host: &Host,
    id: &InstanceId,
    interfaces: &[HostInterface],
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let tag = images.helper(tool, host, cancel).await?;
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
    kernel_check: &str,
    cancel: &CancellationToken,
) -> Result<(), RuntimeError> {
    let script = probe_script(kernel_check, &probe_targets(interfaces));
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
pub(crate) fn blocks(interfaces: &[HostInterface]) -> impl Iterator<Item = String> {
    let networks: BTreeSet<String> = interfaces.iter().map(HostInterface::network).collect();
    networks.into_iter().take(MAXIMUM_BLOCKS)
}

/// A few of this machine's own addresses, its LAN interfaces before container bridges.
pub(crate) fn probe_targets(interfaces: &[HostInterface]) -> Vec<String> {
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
/// silence each mean that the packet got out. `check` is about the kernel and comes first.
fn probe_script(check: &str, targets: &[String]) -> String {
    let targets = targets.join(" ");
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
        let script = probe_script(
            &kernel::seccomp_check("/proc"),
            &["203.0.113.20".to_owned(), "192.168.64.1".to_owned()],
        );
        assert!(script.starts_with("export LC_ALL=C\nseccomp=\nwhile read -r key value; do\n"));
        assert!(script.contains("done < /proc/self/status\n"));
        assert!(script.contains("[ ${#hop} -eq 8 ] || { echo \"no default gateway to probe\"; exit 1; }\n"));
        assert!(script.contains("\nfor address in \"$gateway\" 203.0.113.20 192.168.64.1; do\n"));
        assert!(script.ends_with("\ndone\necho kinhin-firewall-holds"));
    }
}
