//! `tasks[].network`: the hosts a task may reach. Only the text is checked, not what a name stands for.

use std::net::Ipv4Addr;

use crate::error::Result;
use crate::text::{is_word, trim_spaces};

/// Reads `example.com`, `*.example.com` or either with a port. What is on this machine needs a port, and what is on the
/// local network is refused.
pub(crate) fn read(raw: &str, key: &str) -> Result<String> {
    let host = trim_spaces(raw).to_lowercase();
    let body = host.strip_prefix("*.").unwrap_or(&host);
    let (name, port) = body
        .split_once(':')
        .map_or((body, None), |(name, port)| (name, Some(port)));
    let is_allowed = |c: char| c.is_lowercase() || c.is_numeric() || c == '.' || c == '-';
    let is_port = |port: &str| port.parse::<u16>().is_ok_and(|port| port > 0) && !port.starts_with('+');
    if !is_word(name, is_allowed, is_allowed) || !port.is_none_or(is_port) {
        invalid!("{key} has '{raw}': use a host name such as example.com or *.example.com[:443]");
    }
    let labels: Vec<&str> = name.split('.').filter(|label| !label.is_empty()).collect();
    let address = ipv4(&labels);
    // The end of an address, which the wildcard would complete.
    let is_wildcard_address = host.contains("*.") && labels.iter().all(|label| label.parse::<i64>().is_ok());
    let is_loopback = address.is_some_and(|address| address.is_loopback());
    if is_wildcard_address || !is_loopback && address.is_some_and(is_private) {
        invalid!("{key} has '{raw}': private and local network addresses are not allowed");
    }
    if port.is_none() && (is_loopback || labels.last() == Some(&"localhost")) {
        invalid!("{key} has '{raw}': a loopback host needs a port, such as localhost:3000");
    }
    Ok(host)
}

/// Whether an address is not one of a single host on the internet.
fn is_private(address: Ipv4Addr) -> bool {
    let [first, second, ..] = address.octets();
    // 100.64.0.0/10 is what providers and Tailscale use.
    let is_shared = first == 100 && (64..=127).contains(&second);
    first == 0 || first >= 224 || address.is_private() || address.is_link_local() || is_shared
}

/// The address in `parts`, in every spelling that system calls read: fewer than four parts, octal and hexadecimal
/// (`127.1`, `0x7f000001`, `2130706433`).
fn ipv4(parts: &[&str]) -> Option<Ipv4Addr> {
    let numbers = parts.iter().map(|part| number(part)).collect::<Option<Vec<u32>>>()?;
    let (last, first) = numbers.split_last()?;
    // The last part fills all the bytes that are left.
    let most = match first.len() {
        0 => u32::MAX,
        1 => 0xff_ffff,
        2 => 0xffff,
        3 => 0xff,
        _ => return None,
    };
    let start = first.iter().fold(0, |address, part| (address << 8) | part);
    let is_address = first.iter().all(|part| *part <= 0xff) && *last <= most;
    is_address.then(|| Ipv4Addr::from(start.wrapping_mul(most.wrapping_add(1)) | last))
}

fn number(text: &str) -> Option<u32> {
    let (digits, radix) = if let Some(digits) = text.strip_prefix("0x") {
        (digits, 16)
    } else if text.len() > 1 && text.starts_with('0') {
        (text, 8)
    } else {
        (text, 10)
    };
    // `inet_aton` on a Mac drops what does not fit, so `6425673729` is 127.0.0.1 too.
    let number = u64::from_str_radix(digits, radix).ok()?;
    u32::try_from(number & 0xffff_ffff).ok()
}
