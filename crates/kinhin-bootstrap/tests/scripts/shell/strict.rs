//! The network rules between strict runners that share a macOS VM, and the removal of one of them. Every program that
//! would change a guest or open a connection is a stand-in, which keeps what it was asked in `asked`.

use kinhin_bootstrap::vm;

use super::*;

const SUDO: &str = r#"unset KH_AS
while :; do
  case "$1" in -n|-H) shift ;; -u) export KH_AS="$2"; shift 2 ;; *) break ;; esac
done
case "$1" in /*) echo "sudo is asked for $1, which could be the real one" >&2; exit 97 ;; esac
exec "$@""#;

/// The user of runner N is 60N. `gone` is there once an account was deleted.
const ID: &str = r#"case "$*" in
  -u) echo 501 ;;
  -un) echo admin ;;
  *) [ ! -e "$KH_ROOT/gone" ] && [ -d "$KH_ROOT/homes/${2:-$1}" ] && echo "60${2##*-r}" ;;
esac"#;

/// Listens for nobody. Who connects reaches its own port, and that of another runner only where `$KH_OPEN` is the
/// address. `$KH_LOST` is an address at which nobody reaches anything, and `$KH_ENDS` ends the listeners once a runner
/// has tried another's.
const PERL: &str = r#"[ "$1 $2" = "-MIO::Socket::IP -e" ] || exit 96
if [ $# = 6 ]; then echo "listen $KH_AS $4 $5" >> "$KH_ROOT/asked"; exit 0; fi
echo "connect $KH_AS $4 $5" >> "$KH_ROOT/asked"
[ "$4" != "$KH_LOST" ] || exit 1
[ ! -e "$KH_ROOT/ended" ] || exit 1
[ "4940${KH_AS##*-r}" != "$5" ] || exit 0
[ -z "$KH_ENDS" ] || : > "$KH_ROOT/ended"
[ "$4" = "$KH_OPEN" ]"#;

const LAUNCHCTL: &str = r#"case "$1 $2" in
  "bootstrap system") [ -z "$KH_NO_START" ] || exit 5; [ -n "$KH_SILENT" ] || : > "$KH_ROOT/ready" ;;
  "print user/602"*) [ -z "$KH_VANISHES" ] || : > "$KH_ROOT/gone" ;;
esac"#;

const PFCTL: &str = r#"[ -z "$KH_PF_REFUSES" ] || case " $*" in *"$KH_PF_REFUSES") exit 1 ;; esac
case "$*" in
  "-a com.apple/kinhin-runners -f -") cat > "$KH_ROOT/rules" ;;
  "-a com.apple/kinhin-runners -sr") [ -n "$KH_NOT_LOADED" ] || cat "$KH_ROOT/rules" ;;
esac"#;

/// `$KH_ALIASES` is what `lo0` has already, which makes adding an alias fail.
const IFCONFIG: &str = r#"if [ $# = 1 ]; then echo "inet $KH_ALIASES"; else [ -z "$KH_ALIASES" ]; fi"#;

/// A program that writes down what it was asked, and then does `body`.
fn noting(guest: &Guest, name: &str, body: &str) {
    let text = format!("#!/bin/bash\necho \"{name} $*\" >> \"$KH_ROOT/asked\"\n{body}\n");
    guest.write_program(&format!("bin/{name}"), &text);
}

/// A guest with `sudo`, the users of three runners, and the harmless programs these scripts need besides.
fn mac() -> Guest {
    let guest = Guest::new();
    for name in ["awk", "sed", "seq", "tee"] {
        let tool = ["/usr/bin", "/bin"].map(|directory| Path::new(directory).join(name));
        symlink(
            tool.iter().find(|tool| tool.exists()).expect(name),
            guest.path("bin").join(name),
        )
        .unwrap();
    }
    for index in 1..=3 {
        fs::create_dir(guest.path(&format!("homes/kinhin-r{index}"))).unwrap();
    }
    noting(&guest, "uname", "echo Darwin");
    guest.write_program("bin/sudo", &format!("#!/bin/bash\n{SUDO}\n"));
    guest.write_program("bin/id", &format!("#!/bin/bash\n{ID}\n"));
    guest
}

fn part_script(guest: &Guest, runners: usize) -> String {
    let own = |name: &str| guest.path(name).display().to_string();
    vm::strict_guest_script(runners)
        .replace("PATH=\"$PATH:/sbin:/usr/sbin\"\n", "")
        .replace("/usr/local/libexec", &own("libexec"))
        .replace("/Library/LaunchDaemons", &own("daemons"))
        .replace("/var/run/kinhin-netgate.ready", &own("ready"))
        .replace("sleep 1\n", ":\n")
}

fn mac_to_part() -> Guest {
    let guest = mac();
    for (name, body) in [
        ("perl", PERL),
        ("launchctl", LAUNCHCTL),
        ("pfctl", PFCTL),
        ("ifconfig", IFCONFIG),
        ("ipconfig", "[ -n \"$KH_NO_ADDRESS\" ] || echo 192.168.64.7"),
        ("pkill", ""),
        ("security", ""),
    ] {
        noting(&guest, name, body);
    }
    guest
}

fn part(guest: &Guest, runners: usize, variables: &[(&str, &str)]) -> Output {
    guest.run(&(part_script(guest, runners) + "echo parted\n"), variables)
}

/// Where the first line that starts with `start` is.
#[track_caller]
fn position(asked: &str, start: &str) -> usize {
    let found = asked.lines().position(|line| line.starts_with(start));
    found.expect(start)
}

// testTheGatekeeperIsInstalledAsARootLaunchDaemonBeforePfLoads, testEveryRunnerIsProbedWhenThereAreMoreThanTwo,
// testIPv4IPv6AndTheVMAddressAreProbedWithTcpAndUdp
#[test]
fn every_runner_tries_every_other_at_every_address_before_any_starts() {
    let guest = mac_to_part();
    let output = part(&guest, 3, &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert!(String::from_utf8_lossy(&output.stdout).ends_with("parted\n"));
    let asked = guest.read("asked");
    let started = position(&asked, "launchctl bootstrap system");
    let loaded = position(&asked, "pfctl -a com.apple/kinhin-runners -f -");
    assert!(
        started < loaded,
        "without the gatekeeper the rules lead nowhere: {asked}"
    );
    assert!(loaded < position(&asked, "connect"), "{asked}");
    for user in 1..=3 {
        for address in ["0.0.0.0", "::1"] {
            let listens = format!("listen kinhin-r{user} {address} 4940{user}");
            assert!(asked.lines().any(|line| line == listens), "{listens}: {asked}");
        }
        for (address, other) in ["127.0.0.1", "::1", "192.168.64.7"]
            .iter()
            .flat_map(|a| [(a, 1), (a, 2), (a, 3)])
        {
            let connects = format!("connect kinhin-r{user} {address} 4940{other}");
            let expected = if user == other { 2 } else { 1 };
            assert_eq!(
                asked.lines().filter(|line| *line == connects).count(),
                expected,
                "{connects}"
            );
        }
    }
    assert!(!asked.contains("-F all"), "the rules stay: {asked}");
    let last = asked.lines().last().unwrap();
    assert_eq!(last, "pkill -f kinhin-probe-[l]istener", "the listeners end");
}

// testTheGatekeeperSourceIsEmbeddedAndTheDaemonRunsOnBothProxyAliases,
// testEveryRunnerGetsRedirectAndGuardRulesForTcpAndUdpIPv4AndIPv6
#[test]
fn the_gatekeeper_knows_the_users_and_gets_all_that_stays_inside() {
    let guest = mac_to_part();
    let output = part(&guest, 2, &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let source = include_str!("../../../src/scripts/vm/netgate.pl");
    let source = source.replace("/var/run/kinhin-netgate.ready", guest.path("ready").to_str().unwrap());
    assert!(guest.read("libexec/kinhin-netgate.pl") == source, "it is there whole");
    let daemon = guest.read("daemons/dev.kinhin.netgate.plist");
    assert!(
        daemon.contains("    <string>601</string>\n    <string>602</string>\n  </array>"),
        "{daemon}"
    );
    let rules = guest.read("rules");
    for (family, proxy) in [("inet", "127.0.0.254"), ("inet6", "fd6b:696e:6869:6e00::1")] {
        for rule in [
            format!("rdr on lo0 {family} proto {{ tcp udp }} from any to any -> {proxy} port 45999"),
            format!("pass in quick on lo0 proto {{ tcp udp }} from any to {proxy} user root"),
            format!("block drop in quick on lo0 proto {{ tcp udp }} from any to {proxy}"),
            format!("block drop out quick on lo0 proto {{ tcp udp }} from {proxy} to any"),
        ] {
            assert!(rules.lines().any(|line| line == rule), "{rule}: {rules}");
        }
    }
}

// testRulesThatDoNotSeparateTheUsersFailTheScript and the tests after it
#[test]
fn a_guest_whose_runners_are_not_parted_for_certain_is_refused() {
    let anchor = "-a com.apple/kinhin-runners -f -";
    for (variable, value, says, loaded) in [
        (
            "KH_OPEN",
            "127.0.0.1",
            "runner 1 still reaches runner 2 on 127.0.0.1",
            true,
        ),
        ("KH_OPEN", "::1", "runner 1 still reaches runner 2 on ::1", true),
        (
            "KH_OPEN",
            "192.168.64.7",
            "runner 1 still reaches runner 2 on 192.168.64.7",
            true,
        ),
        ("KH_LOST", "::1", "runner 1 lost its own loopback service on ::1", true),
        // Then "out of reach" would prove nothing.
        (
            "KH_ENDS",
            "1",
            "runner 1 lost its own loopback service on 127.0.0.1",
            true,
        ),
        ("KH_NO_ADDRESS", "1", "the VM has no address on en0 to probe", true),
        ("KH_NOT_LOADED", "1", "proxy rules are not loaded", true),
        ("KH_PF_REFUSES", anchor, "pf refused the rules", false),
        ("KH_PF_REFUSES", "-E", "could not enable pf", false),
        ("KH_PF_REFUSES", "/etc/pf.conf", "could not load /etc/pf.conf", false),
        ("KH_NO_START", "1", "could not start the network gatekeeper", false),
        ("KH_SILENT", "1", "network gatekeeper did not start", false),
        (
            "KH_ALIASES",
            "127.0.0.1",
            "could not add the proxy alias 127.0.0.254 to lo0",
            false,
        ),
        ("KH_VANISHES", "1", "user kinhin-r1 does not exist", false),
    ] {
        let guest = mac_to_part();
        // Of an earlier gatekeeper, which must not pass for the new one.
        fs::write(guest.path("ready"), "").unwrap();
        let output = part(&guest, 2, &[(variable, value)]);
        assert_eq!(output.status.code(), Some(1), "{says}: {}", stderr(&output));
        let message = stderr(&output);
        let expected = format!("kinhin: runner network rules: {says}; refusing to share this guest between runners\n");
        assert!(message.ends_with(&expected), "{message}");
        assert!(!String::from_utf8_lossy(&output.stdout).contains("parted"));
        assert!(!guest.path("ready").exists(), "{says}");
        let asked = guest.read("asked");
        assert_eq!(asked.contains("-F all"), loaded, "{says}: {asked}");
        assert!(asked.contains("launchctl bootout system/dev.kinhin.netgate"), "{asked}");
    }
}

// testAnExistingProxyAliasIsAcceptedOnARerun
#[test]
fn addresses_of_an_earlier_run_are_fine() {
    let guest = mac_to_part();
    let aliases = "127.0.0.254 inet6 fd6b:696e:6869:6e00::1";
    let output = part(&guest, 2, &[("KH_ALIASES", aliases)]);
    assert!(output.status.success(), "{}", stderr(&output));
}

#[test]
fn a_guest_without_a_tool_is_refused_by_its_name() {
    for tool in ["awk", "ifconfig", "ipconfig", "launchctl", "perl", "pfctl", "pkill"] {
        let guest = mac_to_part();
        fs::remove_file(guest.path("bin").join(tool)).unwrap();
        // Making the users must not hide what is asked here.
        let output = part(&guest, 2, &[]);
        assert_eq!(output.status.code(), Some(1), "{tool}");
        let message = stderr(&output);
        assert!(message.contains(&format!("this guest has no {tool};")), "{message}");
    }
}

// testLinuxGetsAWarningAndNoRulesBecauseNftCannotExpressIt, but as an error
#[test]
fn a_linux_guest_is_never_shared_by_strict_runners() {
    let guest = mac_to_part();
    noting(&guest, "uname", "echo Linux");
    noting(&guest, "sudo", "exec \"$@\"");
    let output = part(&guest, 2, &[]);
    assert_eq!(output.status.code(), Some(1));
    let message = stderr(&output);
    assert!(
        message.contains("share one network, which nothing can part"),
        "{message}"
    );
    assert!(!guest.read("asked").contains("pfctl"));
}

/// `$KH_LIVES` signals leave its processes alive.
const KILL: &str = "echo signal >> \"$KH_ROOT/signals\"";
const PGREP: &str = r#"n="$(cat "$KH_ROOT/signals" 2>/dev/null | grep -c signal)"; [ "$n" -lt "${KH_LIVES:-0}" ]"#;
const DSCL: &str = r#"case "$2 $3" in
  "-read /Groups/"*) [ -n "$KH_GROUP_STAYS" ] ;;
  "-read "*) echo "NFSHomeDirectory: ${KH_HOME:-$3}" ;;
  "-delete /Users/"*) [ -n "$KH_USER_STAYS" ] || : > "$KH_ROOT/gone" ;;
esac"#;
const IPCS: &str =
    r#"[ "$1" = -m ] && [ ! -e "$KH_ROOT/removed" ] && echo "m 77 0x006b696e --rw-rw-rw- $KH_OWNER staff""#;

/// Removes runner 2 of a guest where runners 1 and 3 go on.
fn remove(variables: &[(&str, &str)]) -> (Output, String) {
    let guest = mac();
    for (name, body) in [
        ("kill", KILL),
        ("pkill", KILL),
        ("pgrep", PGREP),
        ("dscl", DSCL),
        ("ipcs", IPCS),
        ("ipcrm", ": > \"$KH_ROOT/removed\""),
        ("launchctl", ""),
        ("crontab", ""),
        ("chflags", ""),
        ("rm", ""),
        ("find", "case \"$*\" in *-print*) printf '%s' \"$KH_LEFT\" ;; esac"),
    ] {
        // The harmless one is a link to the program of this machine, which nothing may write through.
        let _ = fs::remove_file(guest.path("bin").join(name));
        noting(&guest, name, body);
    }
    let script = vm::remove_runner_script(2)
        .replace("sleep 1\n", ":\n")
        .replace("[ -d \"$d\" ] || continue", ":");
    let output = guest.run(&script, variables);
    let asked = guest.read("asked");
    (output, asked)
}

// testProcessesAreKilledBeforeTheAccountIsRemoved, testAJobPutBackWhileTheUserWasBeingKilledIsRemovedAsWell,
// testFilesAreUnlockedBeforeTheSweepDeletesThem, testOnlyTheNamedUsersFilesAreTouched
#[test]
fn a_finished_runner_goes_with_all_it_left_and_the_others_keep_theirs() {
    let (output, asked) = remove(&[("KH_LIVES", "4"), ("KH_OWNER", "kinhin-r2")]);
    assert!(output.status.success(), "{}", stderr(&output));
    let account = position(&asked, "dscl . -delete /Users/kinhin-r2");
    let last_signal = asked.lines().collect::<Vec<_>>();
    let last_signal = last_signal.iter().rposition(|line| line.starts_with("pkill")).unwrap();
    assert!(
        position(&asked, "kill -9 -1") < last_signal && last_signal < account,
        "{asked}"
    );
    for job in ["launchctl bootout user/602", "crontab -r -u kinhin-r2"] {
        assert!(position(&asked, job) < position(&asked, "kill"), "{asked}");
        let last = asked
            .lines()
            .collect::<Vec<_>>()
            .iter()
            .rposition(|line| *line == job)
            .unwrap();
        assert!(last > last_signal, "a job that was put back goes too: {asked}");
    }
    for directory in [
        "/private/tmp",
        "/private/var/protected",
        "/System/Library/AssetsV2",
        "/usr/local",
    ] {
        let unlocks = position(&asked, &format!("find {directory} -xdev -uid 602 -exec chflags"));
        assert!(unlocks < position(&asked, &format!("find {directory} -xdev -uid 602 -delete")));
    }
    for line in [
        "ipcrm -m 77",
        "dscl . -delete /Groups/kinhin-r2",
        "rm -rf /Users/kinhin-r2",
    ] {
        assert!(asked.lines().any(|asked| asked == line), "{line}: {asked}");
    }
    for other in ["kinhin-r1", "kinhin-r3", "601", "603", "pfctl", "netgate"] {
        assert!(!asked.contains(other), "{other}: {asked}");
    }
}

#[test]
fn what_belongs_to_another_runner_or_is_no_home_of_a_runner_stays() {
    let (output, asked) = remove(&[("KH_OWNER", "kinhin-r1"), ("KH_HOME", "/Users/admin")]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert!(!asked.contains("ipcrm") && !asked.contains("rm -rf"), "{asked}");
}

// testAProcessThatWillNotDieLeavesTheAccountAndFails, testAGroupThatSurvivesTheDeletionFailsTheReap,
// testMacSharedMemoryThatSurvivesFailsTheReap
#[test]
fn a_runner_of_which_something_stays_is_an_error() {
    let (output, asked) = remove(&[("KH_LIVES", "1000")]);
    assert_eq!(output.status.code(), Some(1));
    assert!(
        !asked.contains("-delete"),
        "an account with processes is not half removed: {asked}"
    );
    for stays in [
        ("KH_USER_STAYS", "1"),
        ("KH_GROUP_STAYS", "1"),
        // Without the account, `ipcs` has the owner by number.
        ("KH_OWNER", "602"),
        ("KH_LEFT", "/private/tmp/left"),
    ] {
        let (output, _) = remove(&[stays]);
        assert_eq!(output.status.code(), Some(1), "{stays:?}");
    }
}

#[test]
fn a_runner_that_is_gone_is_fine_and_a_linux_guest_is_an_error() {
    let guest = mac();
    fs::write(guest.path("gone"), "").unwrap();
    let output = guest.run(&vm::remove_runner_script(2), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    noting(&guest, "uname", "echo Linux");
    let output = guest.run(&vm::remove_runner_script(2), &[]);
    assert_eq!(output.status.code(), Some(1));
    assert!(stderr(&output).contains("only a macOS guest is shared by strict runners"));
}
