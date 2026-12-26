//! `OutsideRunnerRequestTests` and `OutsideRunnerAddressTests`.

use std::io::ErrorKind;
use std::net::IpAddr;

use kinhin_domain::{CategorizedError, ErrorCategory, RuntimeError};
use kinhin_outside::Error;
use kinhin_outside::address::is_public;
use kinhin_outside::credential::Credential;
use kinhin_outside::frame::{Call, Frame, MAXIMUM_PAYLOAD, Stream, exit_status, output, receive, send};
use kinhin_outside::request::{MAXIMUM_BYTES, Request, Share};
use kinhin_outside::text::{is_plain_path, is_safe_name, shell_word};
use proptest::prelude::*;

use crate::{RUNNER, SECRET, bundle, credential};

fn ask(tool: &str, arguments: &[&str]) -> Result<Request, Error> {
    Request::parse(&Call {
        tool: tool.to_owned(),
        arguments: arguments.iter().map(|&argument| argument.to_owned()).collect(),
    })
}

/// The calls in Atlassian's 6.0.8 scripts, as written there.
#[test]
fn the_calls_of_atlassians_scripts() {
    let name = || "vm".to_owned();
    for (line, expected) in [
        ("list --source local -q", Request::List),
        ("pull ghcr.io/atlassian/bitbucket-pipelines-tart-clone:1", Request::Pull),
        ("clone ghcr.io/a/b:1 vm", Request::Clone(name())),
        (
            "clone ghcr.io/a/b:1 {0a}-clone",
            Request::Clone("{0a}-clone".to_owned()),
        ),
        ("set vm --cpu 12 --memory 32768", Request::Set(name())),
        ("ip vm --wait 30000", Request::Ip(name())),
        ("stop vm", Request::Stop(name())),
        ("delete vm b", Request::Delete(vec![name(), "b".to_owned()])),
        (
            "run vm --no-audio --no-graphics --dir=tmp:/w/u/tmp --dir=/Volumes/S/build:/w",
            Request::Run {
                name: name(),
                shares: [("tmp", "/w/u/tmp"), ("build", "/w")]
                    .map(|(name, path)| Share {
                        name: name.to_owned(),
                        path: path.to_owned(),
                    })
                    .to_vec(),
            },
        ),
    ] {
        let arguments: Vec<_> = line.split(' ').collect();
        assert_eq!(ask("tart", &arguments).unwrap(), expected, "{line}");
    }
    let command = "cd \"/a b\" && x";
    let ssh = ask("sshpass", &["-p", "admin", "ssh", "admin@192.168.64.7", command]).unwrap();
    let address = "192.168.64.7".parse().unwrap();
    let command = command.to_owned();
    assert_eq!(ssh, Request::Ssh { address, command });
}

#[test]
fn anything_else_is_refused() {
    for line in [
        "",
        "list",
        "list --source oci -q",
        "exec vm sh",
        "export vm",
        "push a b",
        "pull",
        "pull --insecure",
        "clone a",
        "clone a -x",
        "clone a b/c",
        "clone a b\n",
        "clone a ..",
        "clone a ../b",
        "clone -x b",
        "set vm --disk-size 9",
        "set vm --cpu -1 --memory 1",
        "set vm --cpu 1 --memory 1234567890",
        "set b/c --cpu 1 --memory 1",
        "run vm",
        "run vm --no-audio --no-graphics --net-bridged=en0",
        "run vm --no-audio --no-graphics --disk=/etc/passwd",
        "run vm --no-audio --no-graphics --dir=/Users",
        "run vm --no-audio --no-graphics --dir=home:/Users",
        "run vm --no-audio --no-graphics --dir=:/Users",
        "run vm --no-audio --no-graphics --dir=tmp:/w:tag=x",
        "run vm --no-audio --no-graphics --dir=tmp:/a --dir=tmp:/b",
        "run ../vm --no-audio --no-graphics",
        "ip vm",
        "ip vm --resolver arp",
        "ip vm --wait x",
        "ip a/b --wait 1",
        "stop a/b",
        "delete",
        "delete a --x",
        "list --source local -q x\0",
    ] {
        let arguments: Vec<_> = line.split(' ').collect();
        let refused = ask("tart", &arguments).unwrap_err().to_string();
        assert!(refused.starts_with("kinhin refuses this: "), "{line}: {refused}");
        assert!(!refused.contains(['\n', '\0']), "{line}");
    }
    let long = "a".repeat(MAXIMUM_BYTES + 1);
    let why = "kinhin refuses this: a request this long or with a NUL";
    assert_eq!(ask("tart", &["pull", &long]).unwrap_err().to_string(), why);
    // A long name is cut, so it cannot fill the log.
    assert!(ask("tart", &["pull", &long[..9999]]).unwrap_err().to_string().len() < 200);
    for arguments in [
        &["-p", "admin", "ssh", "root@1.2.3.4", "x"][..],
        &["-p", "admin", "ssh", "admin@-oProxyCommand=x", "x"],
        &["-p", "admin", "ssh", "admin@host", "x"],
        &["-p", "admin", "ssh", "admin@01.2.3.4", "x"],
        &["-p", "admin", "ssh", "admin@::1", "x"],
        &["-p", "admin", "scp", "admin@1.2.3.4", "x"],
        &["-e", "admin", "ssh", "admin@1.2.3.4", "x"],
        &["-p", "admin", "ssh", "admin@1.2.3.4", "x", "y"],
    ] {
        ask("sshpass", arguments).unwrap_err();
    }
    let why = "kinhin refuses this: the tool 'sh\\n'";
    assert_eq!(ask("sh\n", &["-c"]).unwrap_err().to_string(), why);
}

proptest! {
    /// A runner that sends garbage gets an answer, and nothing of it becomes an option or a path.
    #[test]
    fn no_call_breaks_the_helper(tool in "tart|sshpass|.*", arguments in prop::collection::vec("[-a-z/.:=@{ ]{0,12}|.*", 0..7)) {
        let arguments: Vec<_> = arguments.iter().map(String::as_str).collect();
        if let Ok(Request::Clone(name) | Request::Stop(name) | Request::Ip(name)) = ask(&tool, &arguments) {
            prop_assert!(!name.starts_with(['-', '.']) && !name.contains(['/', ' ']));
        }
    }

    #[test]
    fn a_quoted_word_is_one_word(value in "[^\0]*") {
        let word = shell_word(&value);
        let inner = word.strip_prefix('\'').and_then(|word| word.strip_suffix('\''));
        prop_assert_eq!(inner.map_or(word.clone(), |inner| inner.replace(r"'\''", "'")), value);
    }

    /// Whatever arrives, it is a frame or an error, and never more than the limit is asked for.
    #[test]
    fn no_bytes_break_the_reader(bytes in prop::collection::vec(any::<u8>(), 0..40)) {
        let read = async { receive(&mut bytes.as_slice()).await };
        if let Ok(frame) = block_on(read) {
            let mut again = Vec::new();
            block_on(send(&mut again, &frame)).unwrap();
            prop_assert!(bytes.starts_with(&again));
        }
    }
}

fn block_on<T>(future: impl Future<Output = T>) -> T {
    tokio::runtime::Builder::new_current_thread()
        .build()
        .unwrap()
        .block_on(future)
}

#[tokio::test]
async fn frames_arrive_as_they_were_sent() {
    let bytes = [0, 255, 10, 13, 0xC3];
    let mut wire = Vec::new();
    let frames: Vec<_> = output(Stream::Stderr, &bytes)
        .chain(output(Stream::Stdout, b"x"))
        .chain([Frame::Exit(7), Frame::Request(b"{}".to_vec())])
        .collect();
    for frame in &frames {
        send(&mut wire, frame).await.unwrap();
    }
    let mut wire = wire.as_slice();
    for frame in frames {
        assert_eq!(receive(&mut wire).await.unwrap(), frame);
    }
    assert_eq!(receive(&mut wire).await.unwrap_err().kind(), ErrorKind::UnexpectedEof);

    let big = vec![0; MAXIMUM_PAYLOAD + 5];
    let sizes = output(Stream::Stdout, &big).map(|frame| match frame {
        Frame::Output(Stream::Stdout, data) => data.len(),
        _ => 0,
    });
    assert_eq!(sizes.collect::<Vec<_>>(), [MAXIMUM_PAYLOAD, 5]);
    let too_long = send(&mut Vec::new(), &Frame::Request(big)).await.unwrap_err();
    assert_eq!(too_long.kind(), ErrorKind::InvalidInput);
}

#[tokio::test]
async fn a_malformed_frame_is_not_believed() {
    for (bytes, kind) in [
        // A length over the limit, before anything of it is read.
        (&[1, 255, 255, 255, 255][..], ErrorKind::InvalidData),
        (&[1, 0, 16, 0, 1], ErrorKind::InvalidData),
        // No such kind.
        (&[0, 0, 0, 0, 0], ErrorKind::InvalidData),
        (&[5, 0, 0, 0, 0], ErrorKind::InvalidData),
        // An exit status has one byte.
        (&[3, 0, 0, 0, 0], ErrorKind::InvalidData),
        (&[3, 0, 0, 0, 2, 0, 0], ErrorKind::InvalidData),
        // It ends in the middle.
        (&[4, 0, 0, 0, 2, 0], ErrorKind::UnexpectedEof),
        (&[4, 0], ErrorKind::UnexpectedEof),
    ] {
        let mut bytes = bytes;
        assert_eq!(receive(&mut bytes).await.unwrap_err().kind(), kind);
    }
}

/// Swift cuts a status to its last eight bits, so 256 becomes a success.
#[test]
fn a_failure_never_becomes_a_success() {
    assert_eq!([0, 1, 7, 255, 256, -1].map(exit_status), [0, 1, 7, 255, 1, 1]);
}

#[test]
fn a_credential_has_five_parts() {
    let credential = credential();
    let braced = format!("{{{RUNNER}}}");
    assert_eq!(credential.folder(), RUNNER);
    assert_eq!(
        [&credential.workspace, &credential.repository, &credential.runner],
        [&braced; 3]
    );
    assert_eq!(credential.secret.expose(), SECRET);
    assert_eq!(
        credential.secret_argument().expose(),
        "\"-Dbitbucket.pipelines.runner.oauth.client.secret=s3cr3t\\\\with\\\"quotes\"\n"
    );
    assert!(!format!("{credential:?}").contains("s3cr3t"));
    let whole = Credential::parse(&format!("{RUNNER}||{RUNNER}|c|s")).unwrap();
    assert_eq!(whole.repository, "");
    for bad in [
        String::new(),
        "a|b|c|d|e".to_owned(),
        format!("{RUNNER}||{{../../x}}|c|s"),
        format!("{RUNNER}|x|{RUNNER}|c|s"),
        format!("{RUNNER}||{}|c|s", RUNNER.replace('-', "0")),
        format!("{RUNNER}||{RUNNER}|c|s\n-Dx"),
        format!("{RUNNER}||{RUNNER}||s"),
        format!("{RUNNER}||{RUNNER}|c|"),
        format!("{}|more", bundle()),
    ] {
        let refused = Credential::parse(&bad).unwrap_err();
        let why = "kinhin refuses this: a malformed Bitbucket runner credential";
        assert_eq!(refused.to_string(), why, "{bad}");
    }
}

#[test]
fn only_plain_names_and_paths_are_taken() {
    let names = ["kinhin-1", "a.b_C", "", ".", "..", "a/b", "a b", "é", "a\n"].map(is_safe_name);
    assert_eq!(names, [true, true, false, false, false, false, false, false, false]);
    let paths = ["/", "/a b/é", "a", "", "/a\nb", "/a\u{7F}"].map(is_plain_path);
    assert_eq!(paths, [true, true, false, false, false, false]);
    let words = ["/a/b-c.d_e@f:g+h,i", "", "a b", "$x", "it's"].map(shell_word);
    assert_eq!(words, ["/a/b-c.d_e@f:g+h,i", "''", "'a b'", "'$x'", r"'it'\''s'"]);
}

#[test]
fn only_public_addresses_are_reached() {
    let check = |list: &str, expected: bool| {
        for address in list.split_whitespace() {
            assert_eq!(is_public(address.parse::<IpAddr>().unwrap()), expected, "{address}");
        }
    };
    check(
        "0.0.0.0 0.1.2.3 127.0.0.1 127.255.255.254 10.0.0.1 172.16.0.1 172.31.255.255 192.168.1.10 169.254.169.254 \
         100.64.0.1 100.127.255.255 224.0.0.251 239.255.255.250 240.0.0.1 255.255.255.255 192.0.0.8 198.18.0.1 \
         198.19.255.255 192.0.2.1 192.0.2.254 198.51.100.1 203.0.113.200 :: ::1 ::127.0.0.1 ::ffff:127.0.0.1 ::ffff:10.0.0.1 ::ffff:0.0.0.0 ::ffff:169.254.1.1 fe80::1 \
         febf::1 fec0::1 fc00::1 fd12:3456::1 ff02::1 ff05::1:3 64:ff9b::7f00:1 64:ff9b::a00:1 64:ff9b:1::1 \
         2002:7f00:1::1 2002:c0a8:101::1 2001::1 2001:db8::1 100::1 ::2",
        false,
    );
    check(
        "1.1.1.1 8.8.8.8 13.227.180.4 100.63.255.255 100.128.0.1 172.15.0.1 172.32.0.1 198.17.0.1 198.20.0.1 192.0.1.1 \
         223.255.255.1 2606:4700:4700::1111 2a00:1450:4001:80b::200e ::ffff:1.1.1.1 64:ff9b::101:101 2002:101:101::1",
        true,
    );
}

#[test]
fn an_error_is_one_of_the_runtime() {
    let io = Error::from(std::io::Error::from(ErrorKind::NotFound));
    let file = Error::from(kinhin_core::Error::NoFileName);
    let runtime = Error::from(RuntimeError::StreamUnsupported);
    assert_eq!(runtime.to_string(), RuntimeError::StreamUnsupported.to_string());
    for error in [
        io,
        file,
        runtime,
        Error::Step("x".to_owned()),
        Error::NoLandlock("y".to_owned()),
    ] {
        assert_eq!(error.category(), ErrorCategory::Runtime);
    }
    assert_eq!(Error::from(RuntimeError::Cancelled).to_string(), "cancelled");
}
