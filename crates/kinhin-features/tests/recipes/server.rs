//! `ProServerTests`

use kinhin_features::recipes::ProServer;

#[test]
fn the_spellings_of_one_server_are_one_origin() {
    for address in [
        "https://pro.kinhin.dev",
        "https://PRO.kinhin.dev/",
        " HTTPS://pro.kinhin.dev:443",
    ] {
        let server = ProServer::new(address).unwrap();
        assert_eq!(server.origin(), ProServer::PUBLIC, "{address}");
        assert!(server.takes_unbound_token() && !server.is_here());
    }
    for (address, origin) in [
        ("https://pro.kinhin.dev:8443", "https://pro.kinhin.dev:8443"),
        ("http://127.0.0.1:8787/", "http://127.0.0.1:8787"),
        ("http://[::1]:8787", "http://[::1]:8787"),
        ("http://localhost", "http://localhost"),
    ] {
        let server = ProServer::new(address).unwrap();
        assert_eq!(server.origin(), origin);
        assert_eq!(server.takes_unbound_token(), origin.starts_with("http:"));
    }
}

#[test]
fn unsafe_addresses_are_refused_and_not_repeated() {
    for address in [
        "http://pro.kinhin.dev",
        "http://127.0.0.1.evil.test",
        "ftp://pro.kinhin.dev",
        "pro.kinhin.dev",
        "",
        "https://sam:hunter2secret@pro.kinhin.dev",
        "https://sam@pro.kinhin.dev",
        "https://pro.kinhin.dev/path",
        "https://pro.kinhin.dev?x=1",
        "https://",
        "https://pro.kinhin.dev#x",
    ] {
        let refused = ProServer::new(address).unwrap_err().to_string();
        assert!(refused.starts_with("the server address can't be used: "), "{address}");
        assert!(!refused.contains("hunter2"), "{refused}");
    }
}
