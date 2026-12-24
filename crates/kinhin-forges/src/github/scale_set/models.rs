//! What the Actions service answers. Ported from `GitHubScaleSetModels.swift`.

use base64::Engine as _;
use base64::prelude::BASE64_URL_SAFE_NO_PAD;
use kinhin_domain::Timestamp;
use serde::Deserialize;
use serde_json::Value;

use crate::json::lenient;

/// The one kind of message there is.
const JOB_MESSAGES: &str = "RunnerScaleSetJobMessages";

/// The answer to a registration token: the way to the Actions service.
#[derive(Deserialize)]
pub(super) struct Registration {
    pub(super) url: String,
    pub(super) token: String,
}

/// When a JSON web token ends, in seconds since 1970. It is not checked: only GitHub has to trust it.
pub(super) fn expiry(token: &str) -> Option<f64> {
    #[derive(Deserialize)]
    struct Claims {
        exp: f64,
    }
    let claims = token.split('.').nth(1)?.trim_end_matches('=');
    let claims = BASE64_URL_SAFE_NO_PAD.decode(claims).ok()?;
    let Claims { exp } = serde_json::from_slice(&claims).ok()?;
    Some(exp)
}

#[derive(Deserialize)]
pub(super) struct List<T> {
    pub(super) value: Vec<T>,
}

#[derive(Deserialize)]
pub(super) struct RunnerGroup {
    pub(super) id: i64,
    pub(super) name: String,
}

#[derive(Deserialize)]
pub(super) struct ScaleSet {
    pub(super) id: i64,
    #[serde(default)]
    labels: Vec<Label>,
    #[serde(default, deserialize_with = "lenient")]
    pub(super) statistics: Option<Statistics>,
}

/// Some servers answer with the bare name.
#[derive(Deserialize)]
#[serde(untagged)]
enum Label {
    Name(String),
    Full { name: String },
}

impl ScaleSet {
    /// Whether it has the label `name`. GitHub does not tell upper from lower case.
    pub(super) fn has_label(&self, name: &str) -> bool {
        let mut labels = self.labels.iter().map(|label| match label {
            Label::Name(name) | Label::Full { name } => name,
        });
        labels.any(|label| label.eq_ignore_ascii_case(name))
    }
}

/// How busy a scale set is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Statistics {
    /// The jobs that GitHub counts on this scale set for, running ones included.
    pub(super) total_assigned_jobs: usize,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct SessionAnswer {
    pub(super) session_id: String,
    pub(super) message_queue_url: String,
    pub(super) message_queue_access_token: String,
    #[serde(default, deserialize_with = "lenient")]
    pub(super) statistics: Option<Statistics>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct MessageAnswer {
    message_id: i64,
    #[serde(default)]
    message_type: String,
    #[serde(default)]
    body: String,
    #[serde(default, deserialize_with = "lenient")]
    statistics: Option<Statistics>,
}

/// One message from the queue.
#[derive(Debug, PartialEq)]
pub(super) struct Message {
    pub(super) id: i64,
    pub(super) statistics: Option<Statistics>,
    pub(super) events: Vec<JobEvent>,
    /// How many entries were left out because kinhin does not know them. GitHub's own client leaves them out too: a message
    /// that is never taken comes again for ever, and keeps back those after it.
    pub(super) unknown: usize,
}

impl From<MessageAnswer> for Message {
    fn from(answer: MessageAnswer) -> Self {
        let entries = Some(&answer.body).filter(|body| answer.message_type == JOB_MESSAGES && !body.is_empty());
        let entries = entries.map_or(Ok(Vec::new()), |body| serde_json::from_str::<Vec<Value>>(body));
        let is_known = answer.message_type == JOB_MESSAGES && entries.is_ok();
        let entries = entries.unwrap_or_default();
        let count = entries.len();
        let events = entries
            .into_iter()
            .filter_map(|entry| JobEvent::deserialize(entry).ok());
        let events: Vec<_> = events.collect();
        Self {
            id: answer.message_id,
            statistics: answer.statistics,
            unknown: count - events.len() + usize::from(!is_known),
            events,
        }
    }
}

/// What happened to a job.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize)]
pub(super) enum JobEventKind {
    /// It waits, and goes to whoever acquires it.
    #[serde(rename = "JobAvailable")]
    Available,
    /// It waits for a runner of this scale set.
    #[serde(rename = "JobAssigned")]
    Assigned,
    /// A runner of this scale set has it.
    #[serde(rename = "JobStarted")]
    Started,
    /// It has ended, or was cancelled before it began.
    #[serde(rename = "JobCompleted")]
    Completed,
}

#[derive(Clone, Debug, PartialEq, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct JobEvent {
    #[serde(rename = "messageType")]
    pub(super) kind: JobEventKind,
    #[serde(rename = "runnerRequestId")]
    pub(super) request: RequestId,
    pub(super) owner_name: String,
    pub(super) repository_name: String,
    pub(super) job_display_name: String,
    /// The runner that has or had it.
    #[serde(default, deserialize_with = "lenient")]
    pub(super) runner_name: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    queue_time: Option<String>,
}

impl JobEvent {
    /// When GitHub queued the job.
    pub(super) fn queued_at(&self) -> Option<Timestamp> {
        self.queue_time.as_deref().and_then(Timestamp::parse_iso8601)
    }
}

/// The number of a job in its scale set. Some servers answer with a text.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Deserialize)]
#[serde(try_from = "Value")]
pub(super) struct RequestId(pub(super) i64);

impl TryFrom<Value> for RequestId {
    type Error = &'static str;

    fn try_from(value: Value) -> Result<Self, Self::Error> {
        let number = value.as_i64().or_else(|| value.as_str()?.parse().ok());
        number.map(Self).ok_or("not a number")
    }
}

/// The jobs that GitHub gave to this scale set.
#[derive(Deserialize)]
pub(super) struct Acquired {
    pub(super) value: Vec<i64>,
}

#[derive(Deserialize)]
pub(super) struct JitConfig {
    #[serde(rename = "encodedJITConfig")]
    pub(super) encoded: String,
}

#[cfg(test)]
mod tests {
    use super::*;

    fn message(kind: &str, body: &str) -> Message {
        let answer = serde_json::json!({ "messageId": 7, "messageType": kind, "body": body,
            "statistics": { "totalAvailableJobs": 1, "totalAssignedJobs": 2 } });
        serde_json::from_value::<MessageAnswer>(answer).unwrap().into()
    }

    // GitHubScaleSetModelsTests, the expiry in the token
    #[test]
    fn a_token_says_when_it_ends() {
        let token = |claims: &str| format!("e30.{}.c2ln", BASE64_URL_SAFE_NO_PAD.encode(claims));
        assert_eq!(
            expiry(&token(r#"{"exp":1798119045,"x":"~~~???"}"#)),
            Some(1_798_119_045.0)
        );
        for bad in ["opaque", "a.!.c", &token("{}")] {
            assert_eq!(expiry(bad), None, "{bad}");
        }
    }

    // GitHubScaleSetHostileTests, for a type nobody knows; Swift refuses the whole message
    #[test]
    fn what_is_not_known_costs_the_other_events_nothing() {
        let started = r#"{"messageType":"JobStarted","runnerRequestId":"12","ownerName":"acme",
            "repositoryName":"web","jobDisplayName":"build","runnerName":"r"}"#;
        let body =
            format!(r#"[{started},{{"messageType":"JobPaused","runnerRequestId":3}},{{"messageType":"JobStarted"}}]"#);
        let read = message(JOB_MESSAGES, &body);
        assert_eq!((read.id, read.unknown, read.events.len()), (7, 2, 1));
        assert_eq!(read.events[0].request, RequestId(12));
        assert_eq!(read.statistics, Some(Statistics { total_assigned_jobs: 2 }));
        for (kind, body, unknown) in [(JOB_MESSAGES, "", 0), (JOB_MESSAGES, "[", 1), ("News", &body, 1)] {
            let read = message(kind, body);
            assert_eq!((read.unknown, read.events.len()), (unknown, 0), "{kind} {body}");
        }
    }

    #[test]
    fn labels_come_with_or_without_their_type() {
        for labels in [r#"["Kinhin"]"#, r#"[{"id":1,"name":"kinhin","type":"System"}]"#] {
            let set: ScaleSet = serde_json::from_str(&format!(r#"{{"id":1,"labels":{labels}}}"#)).unwrap();
            assert!(set.has_label("kinhin") && !set.has_label("other"), "{labels}");
        }
    }

    #[test]
    fn a_request_is_a_number() {
        for (value, number) in [("5", Some(5)), (r#""5""#, Some(5)), ("null", None), (r#""x""#, None)] {
            let read = serde_json::from_str::<RequestId>(value).ok();
            assert_eq!(read.map(|request| request.0), number, "{value}");
        }
    }

    // GitHubScaleSetListenerTests, negative statistics
    #[test]
    fn a_negative_count_is_none() {
        let set = r#"{"id":1,"statistics":{"totalAssignedJobs":-1}}"#;
        assert_eq!(serde_json::from_str::<ScaleSet>(set).unwrap().statistics, None);
    }
}
