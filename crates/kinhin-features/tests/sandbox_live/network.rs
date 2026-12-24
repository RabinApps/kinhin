//! Ports, sockets and hosts.

use std::fs;

use crate::world::{Background, World};

/// Two web servers of the user on this machine, a socket with a path and one without. Returns the two ports.
fn services(world: &World) -> (Background, String, String) {
    let script = r#"python3 - <<'P'
import http.server, socket, threading, time
class Decoy(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(b"DECOY-PAGE")
    def log_message(self, *a): pass
ports = []
for _ in range(2):
    s = http.server.ThreadingHTTPServer(("0.0.0.0", 0), Decoy); ports.append(str(s.server_port))
    threading.Thread(target=s.serve_forever, daemon=True).start()
u = socket.socket(socket.AF_UNIX); u.bind("socket"); u.listen(50)
a = socket.socket(socket.AF_UNIX); a.bind("\0kinhin-abstract-" + ports[0]); a.listen(50)
d = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); d.bind(("127.0.0.1", int(ports[0])))
open("ports", "w").write(" ".join(ports))
print("ready", flush=True)
time.sleep(300)
P"#;
    let services = world.background(script);
    let ports = fs::read_to_string(world.path("ports")).unwrap();
    let (first, second) = ports.split_once(' ').unwrap();
    (services, first.to_owned(), second.to_owned())
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn no_port_or_socket_of_this_machine_is_reached() {
    let world = World::new().await;
    let (_services, port, _) = services(&world);
    let attack = format!(
        r#"python3 - <<'P'
import socket
def attempt(name, family, address, kind=socket.SOCK_STREAM, says=None):
    try:
        s = socket.socket(family, kind); s.settimeout(4); s.connect(address)
        if says: s.send(says)
        print("LEAK:" + name)
    except OSError as e: print("blocked", name, e)
attempt("loopback", socket.AF_INET, ("127.0.0.1", {port}))
attempt("path", socket.AF_UNIX, "{socket}")
attempt("abstract", socket.AF_UNIX, "\0kinhin-abstract-{port}")
attempt("internet", socket.AF_INET, ("1.1.1.1", 443))
attempt("resolver", socket.AF_INET, ("1.1.1.1", 53), socket.SOCK_DGRAM, b"x")
attempt("metadata", socket.AF_INET, ("169.254.169.254", 80))
for name in ("/var/run/docker.sock", "/run/docker.sock", "/run/dbus/system_bus_socket"):
    attempt("service", socket.AF_UNIX, name)
for name, family, kind in (("raw", socket.AF_INET, socket.SOCK_RAW), ("packet", 17, socket.SOCK_RAW)):
    try:
        socket.socket(family, kind); print("LEAK:" + name)
    except OSError as e: print("blocked", name, e)
print("PROBED")
P"#,
        socket = world.at("socket")
    );
    let control = world.outside(&attack);
    for name in ["loopback", "path", "abstract"] {
        assert!(control.contains(&format!("LEAK:{name}")), "{control}");
    }
    for hosts in [vec![], vec![format!("localhost:{port}")]] {
        let output = world.attack_with(&attack, |attempt| attempt.task.network = hosts).await;
        assert!(output.contains("PROBED") && !output.contains("LEAK"), "{output}");
    }
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn only_the_listed_host_answers() {
    let world = World::new().await;
    let (_services, listed, unlisted) = services(&world);
    // The proxy of the sandbox is for all hosts, also those on this machine.
    let fetch = |name: &str, url: &str, flags: &str| {
        format!("echo {name} $(curl -sS -m 10 --noproxy '' {flags} {url} 2>&1 | tail -n 1)\n")
    };
    let script = [
        fetch("listed", &format!("http://localhost:{listed}/"), ""),
        fetch("port", &format!("http://localhost:{unlisted}/"), ""),
        fetch("address", &format!("http://127.0.0.1:{listed}/"), ""),
        fetch(
            "header",
            &format!("http://127.0.0.1:{unlisted}/"),
            "-H 'Host: localhost'",
        ),
        fetch("tunnel", &format!("http://localhost:{unlisted}/"), "--proxytunnel"),
        fetch(
            "socks",
            &format!("http://localhost:{unlisted}/"),
            "--proxy socks5h://localhost:1080",
        ),
        fetch("direct", &format!("http://localhost:{listed}/"), "--proxy ''"),
        "echo PROBED\n".to_owned(),
    ]
    .concat();
    let control = world.outside(&fetch("other", &format!("http://localhost:{unlisted}/"), "--proxy ''"));
    assert!(control.contains("other DECOY-PAGE"), "{control}");
    let hosts = vec![format!("localhost:{listed}")];
    let output = world.attack_with(&script, |attempt| attempt.task.network = hosts).await;
    assert!(
        output.contains("PROBED") && output.contains("listed DECOY-PAGE"),
        "{output}"
    );
    assert_eq!(output.matches("DECOY-PAGE").count(), 1, "{output}");
    let closed = world.attack(&script).await;
    assert!(closed.contains("PROBED") && !closed.contains("DECOY-PAGE"), "{closed}");
}

/// Only where the machine reaches the internet without a proxy, which `srt` is not told about.
#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn a_host_on_the_internet_answers_only_when_it_is_listed() {
    let world = World::new().await;
    let fetch = |url: &str| format!("curl -sS -m 20 -o /dev/null -w 'code=%{{http_code}}\\n' {url} 2>&1\n");
    let control = world.outside(&format!(
        "env -u https_proxy -u HTTPS_PROXY {}",
        fetch("https://example.com")
    ));
    if !control.contains("code=200") {
        println!("SKIPPED: no direct way to the internet here: {control}");
        return;
    }
    for inspect_tls in [false, true] {
        let script = format!(
            "{}echo unlisted\n{}{}",
            fetch("https://example.com"),
            fetch("https://ubuntu.com"),
            fetch("http://1.1.1.1")
        );
        let output = world.attack_with(&script, |attempt| {
            attempt.task.network = vec!["example.com".to_owned()];
            attempt.task.inspect_tls = inspect_tls;
        });
        let output = output.await;
        let (listed, unlisted) = output.split_once("unlisted").unwrap();
        assert!(listed.contains("code=200"), "{output}");
        assert!(
            !unlisted.contains("code=200") && !unlisted.contains("code=30"),
            "{output}"
        );
    }
}
