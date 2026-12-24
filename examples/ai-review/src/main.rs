//! ai-review: asks a local Ollama for a verdict on a diff (decision model, `POST /v1/systemone`) and a written review
//! (chat model, `POST /api/generate`). Standard library only, so it builds with `rustc` and needs no crates. It talks
//! to loopback only: `--ollama` must name 127.0.0.1 or localhost.
//!
//! Writes `decision.json` and `review.md` into `--out` (default: the current folder). Both are computed first and
//! written after, so a failed call leaves no new artifact.

use std::env;
use std::fs;
use std::io::{Read, Write};
use std::net::TcpStream;
use std::path::Path;
use std::process::ExitCode;
use std::time::Duration;

/// The diff sent to the models is cut to this many bytes, on a character boundary.
const MAX_DIFF_BYTES: usize = 16 * 1024;
/// Any reply larger than this is refused.
const MAX_REPLY_BYTES: usize = 8 * 1024 * 1024;
/// Seconds allowed for connecting, sending and receiving one call.
const TIMEOUT: Duration = Duration::from_secs(300);
/// The verdicts the decision model may pick, and what each one means to it.
const CRITERIA: [(&str, &str); 3] = [
    ("approve", "the change is safe to merge as it is"),
    ("request-changes", "the change has a bug, risk or gap that must be fixed first"),
    ("none", "no verdict above fits this change"),
];

fn main() -> ExitCode {
    match run(&env::args().skip(1).collect::<Vec<_>>()) {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("ai-review: {message}");
            ExitCode::FAILURE
        }
    }
}

struct Options {
    diff: String,
    ollama: String,
    decision_model: String,
    review_model: String,
    out: String,
}

fn parse_args(args: &[String]) -> Result<Options, String> {
    let mut diff = None;
    let mut ollama = "127.0.0.1:11434".to_string();
    let mut decision_model = "clef-flash".to_string();
    let mut review_model = "qwen3:8b".to_string();
    let mut out = ".".to_string();
    let mut iter = args.iter();
    while let Some(flag) = iter.next() {
        let value = iter.next().ok_or_else(|| format!("{flag} needs a value"))?.clone();
        match flag.as_str() {
            "--diff" => diff = Some(value),
            "--ollama" => ollama = value,
            "--decision-model" => decision_model = value,
            "--review-model" => review_model = value,
            "--out" => out = value,
            other => return Err(format!("unknown option {other}")),
        }
    }
    Ok(Options {
        diff: diff.ok_or("--diff PATH is required")?,
        ollama,
        decision_model,
        review_model,
        out,
    })
}

/// `host:port` for a loopback host, as the address to connect to. Anything else is refused, so the diff never
/// leaves the machine.
fn loopback_address(spec: &str) -> Result<String, String> {
    let (host, port) = spec.rsplit_once(':').ok_or("--ollama must be host:port, such as 127.0.0.1:11434")?;
    if host != "127.0.0.1" && host != "localhost" {
        return Err("--ollama must be a loopback address (127.0.0.1 or localhost)".into());
    }
    let port: u16 = port.parse().map_err(|_| "the --ollama port is not a number".to_string())?;
    Ok(format!("127.0.0.1:{port}"))
}

fn run(args: &[String]) -> Result<(), String> {
    let options = parse_args(args)?;
    let addr = loopback_address(&options.ollama)?;
    let diff = fs::read_to_string(&options.diff).map_err(|e| format!("cannot read the diff: {e}"))?;
    if diff.trim().is_empty() {
        return Err("the diff is empty; there is nothing to review".into());
    }
    let (shown, cut) = truncate(&diff, MAX_DIFF_BYTES);
    let state = if cut { format!("{shown}\n[diff truncated]\n") } else { shown.to_string() };

    let decision = decide(&addr, &options.decision_model, &state)?;
    let review = review(&addr, &options.review_model, &state)?;

    let out = Path::new(&options.out);
    fs::write(out.join("decision.json"), decision.to_json()).map_err(|e| format!("cannot write decision.json: {e}"))?;
    fs::write(out.join("review.md"), format!("{review}\n")).map_err(|e| format!("cannot write review.md: {e}"))?;
    println!("verdict: {} ({})", decision.choice, decision.model);
    Ok(())
}

struct Decision {
    model: String,
    choice: String,
    probabilities: Vec<(String, f64)>,
}

impl Decision {
    fn to_json(&self) -> String {
        let probabilities: Vec<String> =
            self.probabilities.iter().map(|(option, p)| format!("{}:{p}", quote(option))).collect();
        format!(
            "{{\"model\":{},\"choice\":{},\"probabilities\":{{{}}}}}\n",
            quote(&self.model),
            quote(&self.choice),
            probabilities.join(",")
        )
    }
}

/// Asks the decision model for one verdict. Its answer must be one of the criteria's options.
fn decide(addr: &str, model: &str, state: &str) -> Result<Decision, String> {
    let criteria: Vec<String> =
        CRITERIA.iter().map(|(option, meaning)| format!("{}:{}", quote(option), quote(meaning))).collect();
    let body = format!(
        "{{\"model\":{},\"state\":{},\"questions\":{{\"fix\":{{\"type\":\"choice\",\"instructions\":{},\"criteria\":{{{}}}}}}},\"keep_alive\":\"5m\"}}",
        quote(model),
        quote(state),
        quote("Pick the verdict for this change."),
        criteria.join(",")
    );
    let reply = parse(&post(addr, "/v1/systemone", &body)?)?;
    let fix = reply
        .get("answers")
        .and_then(|answers| answers.get("fix"))
        .ok_or("the decision reply has no answer to the question")?;
    let choice = fix.get("choice").and_then(Json::as_str).ok_or("the decision reply has no choice")?;
    if !CRITERIA.iter().any(|(option, _)| *option == choice) {
        return Err(format!("the decision model chose '{choice}', which is not one of the verdicts"));
    }
    let probabilities = fix
        .get("probabilities")
        .and_then(Json::as_object)
        .ok_or("the decision reply has no probabilities")?
        .iter()
        .filter_map(|(option, p)| p.as_f64().map(|p| (option.clone(), p)))
        .collect();
    Ok(Decision { model: model.to_string(), choice: choice.to_string(), probabilities })
}

/// Asks the chat model for a written review. Thinking is off, so the reply is the review and nothing else.
fn review(addr: &str, model: &str, state: &str) -> Result<String, String> {
    let prompt = format!(
        "Review this code change. List the concrete bugs, risks and gaps, most serious first, in at most 10 short bullet points. If you find none, say so in one sentence.\n\n{state}"
    );
    let body = format!("{{\"model\":{},\"prompt\":{},\"stream\":false,\"think\":false}}", quote(model), quote(&prompt));
    let reply = parse(&post(addr, "/api/generate", &body)?)?;
    let text = reply
        .get("response")
        .and_then(Json::as_str)
        .ok_or("the review reply has no response")?
        .trim()
        .to_string();
    if text.is_empty() {
        return Err("the review model returned an empty review".into());
    }
    Ok(text)
}

/// The HTTP proxy the sandbox requires for every connection, from `HTTP_PROXY` (or `ALL_PROXY`). The sandbox denies
/// direct TCP, so when a proxy is set the request goes through it, even to loopback: the proxy's allowlist is what
/// lets the review reach Ollama.
struct Proxy {
    addr: String,
    /// The `Proxy-Authorization` header value, when the proxy URL carries credentials.
    authorization: Option<String>,
}

fn proxy_from_env() -> Result<Option<Proxy>, String> {
    let raw = ["HTTP_PROXY", "http_proxy", "ALL_PROXY", "all_proxy"]
        .iter()
        .find_map(|key| env::var(key).ok().filter(|value| !value.is_empty()));
    let Some(raw) = raw else { return Ok(None) };
    let rest = raw.strip_prefix("http://").ok_or("the proxy URL must start with http://")?.trim_end_matches('/');
    let (userinfo, addr) = match rest.rsplit_once('@') {
        Some((userinfo, addr)) => (Some(userinfo), addr),
        None => (None, rest),
    };
    let authorization = match userinfo {
        Some(userinfo) => {
            let (user, password) = userinfo.split_once(':').unwrap_or((userinfo, ""));
            let credentials = format!("{}:{}", percent_decode(user)?, percent_decode(password)?);
            Some(format!("Basic {}", base64(credentials.as_bytes())))
        }
        None => None,
    };
    Ok(Some(Proxy { addr: addr.to_string(), authorization }))
}

/// `%XX` escapes decoded; anything else is kept as it is.
fn percent_decode(text: &str) -> Result<String, String> {
    let bytes = text.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' {
            let hex = bytes.get(i + 1..i + 3).and_then(|h| std::str::from_utf8(h).ok());
            let byte = hex.and_then(|h| u8::from_str_radix(h, 16).ok()).ok_or("the proxy URL has a bad % escape")?;
            out.push(byte);
            i += 3;
        } else {
            out.push(bytes[i]);
            i += 1;
        }
    }
    String::from_utf8(out).map_err(|_| "the proxy credentials are not UTF-8".to_string())
}

/// Standard base64 with padding (RFC 4648), for the proxy's basic credentials.
fn base64(bytes: &[u8]) -> String {
    const ALPHABET: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let b = [chunk[0], *chunk.get(1).unwrap_or(&0), *chunk.get(2).unwrap_or(&0)];
        let n = (u32::from(b[0]) << 16) | (u32::from(b[1]) << 8) | u32::from(b[2]);
        for i in 0..4 {
            if i <= chunk.len() {
                out.push(ALPHABET[((n >> (18 - 6 * i)) & 63) as usize] as char);
            } else {
                out.push('=');
            }
        }
    }
    out
}

/// POSTs a JSON body over HTTP/1.1 and returns the reply's body. Handles `Content-Length`-less and chunked replies.
/// With a proxy, the request names the full URL, as a proxy expects.
fn post(addr: &str, path: &str, body: &str) -> Result<String, String> {
    let proxy = proxy_from_env()?;
    let connect_to = proxy.as_ref().map_or(addr, |proxy| proxy.addr.as_str());
    let target = if proxy.is_some() { format!("http://{addr}{path}") } else { path.to_string() };
    let proxy_header = proxy
        .as_ref()
        .and_then(|proxy| proxy.authorization.as_ref())
        .map(|value| format!("Proxy-Authorization: {value}\r\n"))
        .unwrap_or_default();
    let mut stream =
        TcpStream::connect(connect_to).map_err(|e| format!("cannot reach Ollama at {addr} via {connect_to}: {e}"))?;
    stream.set_read_timeout(Some(TIMEOUT)).map_err(|e| e.to_string())?;
    stream.set_write_timeout(Some(TIMEOUT)).map_err(|e| e.to_string())?;
    let request = format!(
        "POST {target} HTTP/1.1\r\nHost: {addr}\r\n{proxy_header}Content-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
        body.len()
    );
    stream.write_all(request.as_bytes()).map_err(|e| format!("cannot send to Ollama: {e}"))?;
    let mut raw = Vec::new();
    (&mut stream)
        .take(MAX_REPLY_BYTES as u64 + 1)
        .read_to_end(&mut raw)
        .map_err(|e| format!("cannot read Ollama's reply: {e}"))?;
    if raw.len() > MAX_REPLY_BYTES {
        return Err("Ollama's reply is too large".into());
    }
    let split = find(&raw, b"\r\n\r\n").ok_or("Ollama sent no complete HTTP reply")?;
    let head = String::from_utf8_lossy(&raw[..split]).to_ascii_lowercase();
    let status = head
        .lines()
        .next()
        .unwrap_or("")
        .split_whitespace()
        .nth(1)
        .and_then(|code| code.parse::<u16>().ok())
        .unwrap_or(0);
    let payload = &raw[split + 4..];
    let chunked = head.lines().any(|line| line.starts_with("transfer-encoding:") && line.contains("chunked"));
    let bytes = if chunked { dechunk(payload)? } else { payload.to_vec() };
    let text = String::from_utf8(bytes).map_err(|_| "Ollama's reply is not UTF-8".to_string())?;
    if !(200..300).contains(&status) {
        let shown: String = text.chars().take(200).collect();
        return Err(format!("Ollama answered {status}: {shown}"));
    }
    Ok(text)
}

fn dechunk(mut data: &[u8]) -> Result<Vec<u8>, String> {
    let mut out = Vec::new();
    loop {
        let end = find(data, b"\r\n").ok_or("a chunk has no size line")?;
        let size_text = std::str::from_utf8(&data[..end]).map_err(|_| "a chunk size is not text")?;
        let size = usize::from_str_radix(size_text.split(';').next().unwrap_or("").trim(), 16)
            .map_err(|_| "a chunk size is not hex")?;
        data = &data[end + 2..];
        if size == 0 {
            return Ok(out);
        }
        if data.len() < size + 2 {
            return Err("a chunk is cut short".into());
        }
        out.extend_from_slice(&data[..size]);
        data = &data[size + 2..];
    }
}

fn find(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    haystack.windows(needle.len()).position(|window| window == needle)
}

/// The longest prefix of `text` that is at most `max` bytes and ends on a character boundary.
fn truncate(text: &str, max: usize) -> (&str, bool) {
    if text.len() <= max {
        return (text, false);
    }
    let mut end = max;
    while !text.is_char_boundary(end) {
        end -= 1;
    }
    (&text[..end], true)
}

/// A JSON string literal for `text`.
fn quote(text: &str) -> String {
    let mut out = String::with_capacity(text.len() + 2);
    out.push('"');
    for c in text.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

#[derive(Debug, PartialEq)]
enum Json {
    Null,
    Bool(bool),
    Num(f64),
    Str(String),
    Arr(Vec<Json>),
    Obj(Vec<(String, Json)>),
}

impl Json {
    fn get(&self, key: &str) -> Option<&Json> {
        match self {
            Json::Obj(fields) => fields.iter().find(|(k, _)| k == key).map(|(_, v)| v),
            _ => None,
        }
    }

    fn as_str(&self) -> Option<&str> {
        if let Json::Str(s) = self { Some(s) } else { None }
    }

    fn as_f64(&self) -> Option<f64> {
        if let Json::Num(n) = self { Some(*n) } else { None }
    }

    fn as_object(&self) -> Option<&[(String, Json)]> {
        if let Json::Obj(fields) = self { Some(fields) } else { None }
    }
}

const MAX_DEPTH: usize = 64;

/// Parses one JSON document. Depth is bounded, so a hostile reply cannot exhaust the stack.
fn parse(text: &str) -> Result<Json, String> {
    let mut parser = Parser { bytes: text.as_bytes(), pos: 0 };
    let value = parser.value(0)?;
    parser.skip_ws();
    if parser.pos != parser.bytes.len() {
        return Err("trailing text after the JSON reply".into());
    }
    Ok(value)
}

struct Parser<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl Parser<'_> {
    fn skip_ws(&mut self) {
        while matches!(self.peek(), Some(b' ' | b'\t' | b'\n' | b'\r')) {
            self.pos += 1;
        }
    }

    fn peek(&self) -> Option<u8> {
        self.bytes.get(self.pos).copied()
    }

    fn expect(&mut self, byte: u8) -> Result<(), String> {
        self.skip_ws();
        if self.peek() == Some(byte) {
            self.pos += 1;
            Ok(())
        } else {
            Err(format!("JSON: expected '{}'", byte as char))
        }
    }

    fn literal(&mut self, word: &str, value: Json) -> Result<Json, String> {
        if self.bytes[self.pos..].starts_with(word.as_bytes()) {
            self.pos += word.len();
            Ok(value)
        } else {
            Err("JSON: unknown literal".into())
        }
    }

    fn value(&mut self, depth: usize) -> Result<Json, String> {
        if depth > MAX_DEPTH {
            return Err("JSON: nested too deeply".into());
        }
        self.skip_ws();
        match self.peek() {
            Some(b'{') => {
                self.pos += 1;
                let mut fields = Vec::new();
                self.skip_ws();
                if self.peek() == Some(b'}') {
                    self.pos += 1;
                    return Ok(Json::Obj(fields));
                }
                loop {
                    self.skip_ws();
                    let key = self.string()?;
                    self.expect(b':')?;
                    fields.push((key, self.value(depth + 1)?));
                    self.skip_ws();
                    match self.peek() {
                        Some(b',') => self.pos += 1,
                        Some(b'}') => {
                            self.pos += 1;
                            return Ok(Json::Obj(fields));
                        }
                        _ => return Err("JSON: expected ',' or '}'".into()),
                    }
                }
            }
            Some(b'[') => {
                self.pos += 1;
                let mut items = Vec::new();
                self.skip_ws();
                if self.peek() == Some(b']') {
                    self.pos += 1;
                    return Ok(Json::Arr(items));
                }
                loop {
                    items.push(self.value(depth + 1)?);
                    self.skip_ws();
                    match self.peek() {
                        Some(b',') => self.pos += 1,
                        Some(b']') => {
                            self.pos += 1;
                            return Ok(Json::Arr(items));
                        }
                        _ => return Err("JSON: expected ',' or ']'".into()),
                    }
                }
            }
            Some(b'"') => self.string().map(Json::Str),
            Some(b't') => self.literal("true", Json::Bool(true)),
            Some(b'f') => self.literal("false", Json::Bool(false)),
            Some(b'n') => self.literal("null", Json::Null),
            Some(b'-' | b'0'..=b'9') => self.number(),
            _ => Err("JSON: unexpected character".into()),
        }
    }

    fn number(&mut self) -> Result<Json, String> {
        let start = self.pos;
        while matches!(self.peek(), Some(b'-' | b'+' | b'.' | b'e' | b'E' | b'0'..=b'9')) {
            self.pos += 1;
        }
        let text = std::str::from_utf8(&self.bytes[start..self.pos]).map_err(|_| "JSON: bad number")?;
        text.parse::<f64>().map(Json::Num).map_err(|_| format!("JSON: bad number {text}"))
    }

    fn string(&mut self) -> Result<String, String> {
        if self.peek() != Some(b'"') {
            return Err("JSON: expected a string".into());
        }
        self.pos += 1;
        let mut out = String::new();
        loop {
            let start = self.pos;
            while !matches!(self.peek(), None | Some(b'"' | b'\\')) {
                self.pos += 1;
            }
            out.push_str(std::str::from_utf8(&self.bytes[start..self.pos]).map_err(|_| "JSON: string is not UTF-8")?);
            match self.peek() {
                None => return Err("JSON: unterminated string".into()),
                Some(b'"') => {
                    self.pos += 1;
                    return Ok(out);
                }
                _ => {
                    self.pos += 1;
                    let escape = self.peek().ok_or("JSON: unterminated escape")?;
                    self.pos += 1;
                    match escape {
                        b'"' => out.push('"'),
                        b'\\' => out.push('\\'),
                        b'/' => out.push('/'),
                        b'b' => out.push('\u{8}'),
                        b'f' => out.push('\u{c}'),
                        b'n' => out.push('\n'),
                        b'r' => out.push('\r'),
                        b't' => out.push('\t'),
                        b'u' => {
                            let high = self.hex4()?;
                            let code = if (0xD800..0xDC00).contains(&high) {
                                if self.bytes.get(self.pos..self.pos + 2) != Some(&b"\\u"[..]) {
                                    return Err("JSON: unpaired surrogate".into());
                                }
                                self.pos += 2;
                                let low = self.hex4()?;
                                if !(0xDC00..0xE000).contains(&low) {
                                    return Err("JSON: unpaired surrogate".into());
                                }
                                0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00)
                            } else {
                                high
                            };
                            out.push(char::from_u32(code).ok_or("JSON: bad code point")?);
                        }
                        _ => return Err("JSON: bad escape".into()),
                    }
                }
            }
        }
    }

    fn hex4(&mut self) -> Result<u32, String> {
        let digits = self.bytes.get(self.pos..self.pos + 4).ok_or("JSON: short \\u escape")?;
        let text = std::str::from_utf8(digits).map_err(|_| "JSON: bad \\u escape")?;
        let value = u32::from_str_radix(text, 16).map_err(|_| "JSON: bad \\u escape")?;
        self.pos += 4;
        Ok(value)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_nested_json() {
        let value = parse(r#"{"a":[1,-2.5e1,true,null],"b":{"c":"x\u00e9\ud83d\ude00"}}"#).unwrap();
        assert_eq!(value.get("b").and_then(|b| b.get("c")).and_then(Json::as_str), Some("xé😀"));
        let items = match value.get("a") {
            Some(Json::Arr(items)) => items,
            other => panic!("expected an array, got {other:?}"),
        };
        assert_eq!(items[1].as_f64(), Some(-25.0));
        assert_eq!(items[2], Json::Bool(true));
        assert_eq!(items[3], Json::Null);
    }

    #[test]
    fn rejects_malformed_json() {
        let deep = "[".repeat(70) + &"]".repeat(70);
        for bad in ["", "{", "[1,]", "{\"a\" 1}", "\"unterminated", "tru", "1 2", "\"\\ud83d\"", deep.as_str()] {
            assert!(parse(bad).is_err(), "accepted {bad:?}");
        }
    }

    #[test]
    fn quote_round_trips_through_the_parser() {
        let text = "line one\n\"quoted\" \\ tab\t and a control \u{1}";
        assert_eq!(parse(&quote(text)).unwrap(), Json::Str(text.to_string()));
    }

    #[test]
    fn truncates_on_a_character_boundary() {
        let text = "aé"; // 'é' is two bytes, at 1..3
        assert_eq!(truncate(text, 2), ("a", true));
        assert_eq!(truncate(text, 3), ("aé", false));
    }

    #[test]
    fn only_loopback_addresses_are_accepted() {
        assert_eq!(loopback_address("127.0.0.1:11434").unwrap(), "127.0.0.1:11434");
        assert_eq!(loopback_address("localhost:9000").unwrap(), "127.0.0.1:9000");
        assert!(loopback_address("192.168.1.10:11434").is_err());
        assert!(loopback_address("example.com:11434").is_err());
        assert!(loopback_address("127.0.0.1").is_err());
        assert!(loopback_address("127.0.0.1:notaport").is_err());
    }

    #[test]
    fn base64_matches_rfc_4648() {
        assert_eq!(base64(b""), "");
        assert_eq!(base64(b"f"), "Zg==");
        assert_eq!(base64(b"fo"), "Zm8=");
        assert_eq!(base64(b"foo"), "Zm9v");
        assert_eq!(base64(b"foob"), "Zm9vYg==");
        assert_eq!(base64(b"fooba"), "Zm9vYmE=");
        assert_eq!(base64(b"foobar"), "Zm9vYmFy");
    }

    #[test]
    fn percent_escapes_are_decoded() {
        assert_eq!(percent_decode("srt.abc%3D%3D").unwrap(), "srt.abc==");
        assert_eq!(percent_decode("plain").unwrap(), "plain");
        assert!(percent_decode("bad%zz").is_err());
        assert!(percent_decode("cut%4").is_err());
    }

    #[test]
    fn decodes_chunked_bodies() {
        assert_eq!(dechunk(b"4\r\nWiki\r\n5;ext=1\r\npedia\r\n0\r\n\r\n").unwrap(), b"Wikipedia");
        assert!(dechunk(b"9\r\nshort\r\n0\r\n\r\n").is_err());
    }

    #[test]
    fn decision_json_lists_each_probability() {
        let decision = Decision {
            model: "clef-flash".into(),
            choice: "approve".into(),
            probabilities: vec![("approve".into(), 0.5), ("none".into(), 0.25)],
        };
        let json = parse(&decision.to_json()).unwrap();
        assert_eq!(json.get("choice").and_then(Json::as_str), Some("approve"));
        assert_eq!(json.get("probabilities").and_then(|p| p.get("none")).and_then(Json::as_f64), Some(0.25));
    }

    #[test]
    fn options_require_a_diff() {
        assert!(parse_args(&[]).is_err());
        let options = parse_args(&["--diff".into(), "change.diff".into()]).unwrap();
        assert_eq!(options.review_model, "qwen3:8b");
        assert!(parse_args(&["--diff".into(), "x".into(), "--bogus".into(), "y".into()]).is_err());
    }
}
