//! Which pools start no strict container, because it would have more access than strict allows. `StrictRefusal.swift`, as
//! far as it is about Apple containers.

/// The options of `container run` that open a way to the Mac, the network or the kernel.
const WIDENING: [&str; 15] = [
    "--ssh",
    "--publish-socket",
    "--publish",
    "--cap-add",
    "--kernel",
    "--network",
    "--virtualization",
    "--volume",
    "--mount",
    "--init-image",
    "--kernel-arg",
    "--env-file",
    "--masked-path",
    "--read-only-path",
    "--runtime",
];
const WIDENING_LETTERS: [char; 3] = ['p', 'v', 'k'];
/// The letters that take no value, so that another can follow in the same argument (`-itv`).
const PLAIN_LETTERS: [char; 3] = ['i', 't', 'd'];

/// Why strict starts no container of a pool with this `docker` and these `flags`; `None` when it does.
#[must_use]
pub fn strict_refusal(docker: bool, flags: &[String]) -> Option<String> {
    let docker = docker.then(|| "Docker inside the container keeps every Linux capability (docker: true)".to_owned());
    let widening = widening_flags(flags);
    let flags = (!widening.is_empty()).then(|| format!("flags: {} widens its access", widening.join(", ")));
    let reasons: Vec<_> = docker.into_iter().chain(flags).collect();
    (!reasons.is_empty()).then(|| reasons.join("; "))
}

/// The widening options among `flags`, as they are written there, each once.
fn widening_flags(flags: &[String]) -> Vec<String> {
    let mut found = Vec::new();
    let mut add = |spelling: String| {
        if !found.contains(&spelling) {
            found.push(spelling);
        }
    };
    let following = flags.iter().skip(1).map(Some).chain([None]);
    for (flag, next) in flags.iter().zip(following) {
        if flag.starts_with("--") {
            let (name, value) = match flag.split_once('=') {
                Some((name, value)) => (name, value),
                None => (flag.as_str(), next.map(String::as_str).unwrap_or_default()),
            };
            if WIDENING.contains(&name) && !is_narrowing(name, value) {
                add(name.to_owned());
            }
        } else if let Some(letters) = flag.strip_prefix('-') {
            for letter in letters.chars() {
                if WIDENING_LETTERS.contains(&letter) {
                    add(format!("-{letter}"));
                }
                if !PLAIN_LETTERS.contains(&letter) {
                    break;
                }
            }
        }
    }
    found
}

/// Some of the options can also tighten a container: `--mount type=tmpfs,…` mounts nothing of the Mac, and a path option
/// only lifts a protection with `NONE`.
fn is_narrowing(name: &str, value: &str) -> bool {
    match name {
        "--mount" => value.split(',').any(|part| part == "type=tmpfs"),
        "--masked-path" | "--read-only-path" => value != "NONE",
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn flags(text: &str) -> Vec<String> {
        text.split_whitespace().map(str::to_owned).collect()
    }

    // StrictRefusalTests.testWideningFlags
    #[test]
    fn what_opens_a_way_out_is_found() {
        for text in [
            "--ssh",
            "--publish-socket /a:/b",
            "--publish=8080:80",
            "-p 8080:80",
            "-p8080:80",
            "--cap-add NET_ADMIN",
            "--cap-add=ALL",
            "--kernel /x",
            "-k /x",
            "--network default",
            "--virtualization",
            "--volume /a:/b",
            "-v /a:/b",
            "-v/a:/b",
            "-itv /a:/b",
            "--mount type=bind,source=/a,target=/b",
            "--mount=type=virtiofs,source=/a,target=/b",
            "--mount",
            "--init-image x",
            "--kernel-arg x",
            "--env-file /etc/x",
            "--masked-path NONE",
            "--read-only-path=NONE",
            "--runtime x",
        ] {
            assert_eq!(widening_flags(&flags(text)).len(), 1, "{text}");
        }
        let harmless = "--shm-size 2g --dns 1.1.1.1 --cap-drop ALL --read-only --tmpfs /tmp -e KEY=v -eKEY=v -uroot \
            --env=A=--ssh --mount type=tmpfs,target=/x --masked-path /sys/x --read-only-path=/sys -i";
        assert_eq!(widening_flags(&flags(harmless)), [""; 0]);
        assert_eq!(widening_flags(&flags("--ssh -v a:b -v c:d")), ["--ssh", "-v"]);
    }

    #[test]
    fn every_reason_is_named() {
        assert_eq!(strict_refusal(false, &[]), None);
        assert_eq!(
            strict_refusal(true, &flags("--ssh -v a:b")).unwrap(),
            "Docker inside the container keeps every Linux capability (docker: true); flags: --ssh, -v widens its access"
        );
        assert_eq!(
            strict_refusal(false, &flags("--ssh")).unwrap(),
            "flags: --ssh widens its access"
        );
    }
}
