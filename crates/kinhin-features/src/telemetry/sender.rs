//! Sends one message to a collector. `TelemetryTransport.swift`, and what the SDK does there.

use std::collections::BTreeMap;
use std::time::Duration;

use http_body_util::BodyExt;
use kinhin_config::{OtlpProtocol, Signal};
use percent_encoding::percent_decode_str;
use reqwest::header::{CONTENT_TYPE, HeaderMap, HeaderValue, TE};
use reqwest::redirect::Policy;
use reqwest::{Certificate, Client, Response, Url};

use super::Error;
use super::settings::{Settings, shown};
use crate::address::is_this_machine;

/// How long a collector may take, as in the SDK.
const LIMIT: Duration = Duration::from_secs(10);
/// The port of gRPC when the address has none.
const GRPC_PORT: u16 = 4317;
/// Where gRPC says how it went.
const GRPC_STATUS: &str = "grpc-status";

/// Why a collector did not take a message.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Refused {
    pub(super) problem: String,
    /// Whether the same message may be taken later.
    pub(super) may_pass: bool,
}

pub(super) struct Sender {
    client: Client,
    /// For this machine, which a proxy does not reach.
    local: Client,
    protocol: OtlpProtocol,
    endpoints: BTreeMap<Signal, Url>,
    headers: HeaderMap,
}

impl Sender {
    /// Trusts only `certificates`, when there are any.
    pub(super) fn new(settings: &Settings, certificates: Option<&[Certificate]>) -> Result<Self, Error> {
        let builder = || {
            let builder = Client::builder()
                .user_agent("Kinhin/1.0")
                .referer(false)
                .timeout(LIMIT)
                // One would take the message and the headers to wherever the collector points.
                .redirect(Policy::none());
            let builder = match settings.protocol {
                OtlpProtocol::HttpProtobuf => builder.http1_only(),
                OtlpProtocol::Grpc => builder.http2_prior_knowledge(),
            };
            match certificates {
                Some(only) => builder.tls_certs_only(only.iter().cloned()),
                None => builder,
            }
        };
        let clients = builder()
            .build()
            .and_then(|client| builder().no_proxy().build().map(|local| (client, local)));
        let clients = clients.map_err(Error::Setup);
        clients.map(|(client, local)| Self {
            client,
            local,
            protocol: settings.protocol,
            endpoints: settings.endpoints.clone(),
            headers: settings.headers.clone(),
        })
    }

    /// Where `signal` goes, if anywhere.
    pub(super) fn endpoint(&self, signal: Signal) -> Option<&Url> {
        self.endpoints.get(&signal)
    }

    /// Sends `message`, which is the request of `signal`, to its endpoint `url`.
    pub(super) async fn send(&self, signal: Signal, url: &Url, message: Vec<u8>) -> Result<(), Refused> {
        let client = if is_this_machine(url) {
            &self.local
        } else {
            &self.client
        };
        let refused = |(why, may_pass): (String, bool)| Refused {
            problem: format!("{} not sent to {}: {why}", signal.as_str(), shown(url)),
            may_pass,
        };
        let request = match self.protocol {
            OtlpProtocol::HttpProtobuf => {
                let request = client.post(url.clone()).headers(self.headers.clone());
                request.header(CONTENT_TYPE, "application/x-protobuf").body(message)
            }
            OtlpProtocol::Grpc => {
                let request = client.post(method(url, signal)).headers(self.headers.clone());
                let request = request.header(CONTENT_TYPE, "application/grpc").header(TE, "trailers");
                request.body(framed(&message))
            }
        };
        let answer = request.send().await.map_err(|error| refused(unreachable(error)))?;
        let status = answer.status();
        if !status.is_success() {
            let may_pass = matches!(status.as_u16(), 408 | 429 | 502..=504);
            return Err(refused((format!("HTTP {status}"), may_pass)));
        }
        if self.protocol == OtlpProtocol::Grpc {
            grpc_result(answer).await.map_err(refused)?;
        }
        Ok(())
    }
}

/// The error with its causes, which say what is wrong. It has no address: that can have a secret in it.
fn unreachable(error: reqwest::Error) -> (String, bool) {
    let error = error.without_url();
    let mut text = error.to_string();
    let mut cause = std::error::Error::source(&error);
    while let Some(error) = cause {
        text = format!("{text}: {error}");
        cause = error.source();
    }
    (text, true)
}

/// The address of the method that takes `signal`.
fn method(url: &Url, signal: Signal) -> Url {
    let (package, service) = match signal {
        Signal::Metrics => ("metrics", "MetricsService"),
        Signal::Traces => ("trace", "TraceService"),
        Signal::Logs => ("logs", "LogsService"),
    };
    let mut method = url.clone();
    method.set_path(&format!("/opentelemetry.proto.collector.{package}.v1.{service}/Export"));
    method.set_query(None);
    if method.port().is_none() && method.scheme() == "http" {
        // It only fails for an address without a machine.
        let _ = method.set_port(Some(GRPC_PORT));
    }
    method
}

/// Not compressed, and how long it is.
fn framed(message: &[u8]) -> Vec<u8> {
    let length = u32::try_from(message.len()).unwrap_or(u32::MAX).to_be_bytes();
    [&[0], length.as_slice(), message].concat()
}

/// How the call went. That stands behind the answer, or before it when there is none.
async fn grpc_result(answer: Response) -> Result<(), (String, bool)> {
    let headers = answer.headers().clone();
    let trailers = if headers.contains_key(GRPC_STATUS) {
        headers
    } else {
        let body = reqwest::Body::from(answer).collect().await.map_err(unreachable)?;
        body.trailers().cloned().unwrap_or_default()
    };
    let text = |value: Option<&HeaderValue>| {
        let value = value.map(HeaderValue::as_bytes).unwrap_or_default();
        String::from_utf8_lossy(value).into_owned()
    };
    let code = text(trailers.get(GRPC_STATUS));
    if code == "0" {
        return Ok(());
    }
    let why = text(trailers.get("grpc-message"));
    let why = percent_decode_str(&why).decode_utf8_lossy().into_owned();
    // The ones that the protocol says to try again.
    let may_pass = matches!(code.as_str(), "1" | "4" | "8" | "10" | "11" | "14" | "15");
    Err((format!("gRPC status {code} {why}").trim_end().to_owned(), may_pass))
}

/// The certificates in `text`, or `None` when there is none.
pub(super) fn certificates(text: &[u8]) -> Result<Option<Vec<Certificate>>, reqwest::Error> {
    let found = Certificate::from_pem_bundle(text)?;
    Ok((!found.is_empty()).then_some(found))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_call_goes_to_the_usual_port_unless_told_otherwise() {
        for (address, expected) in [
            ("http://collector", "http://collector:4317"),
            ("http://collector:9/x?token=1", "http://collector:9"),
            ("https://collector", "https://collector"),
        ] {
            let url = method(&Url::parse(address).unwrap(), Signal::Traces);
            let path = "/opentelemetry.proto.collector.trace.v1.TraceService/Export";
            assert_eq!(url.as_str(), format!("{expected}{path}"));
        }
        assert_eq!(framed(b"ab"), [0, 0, 0, 0, 2, b'a', b'b']);
    }
}
