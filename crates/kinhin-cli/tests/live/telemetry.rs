//! Telemetry against a real OpenTelemetry Collector, which prints what it gets.

use std::time::Duration;

use tokio::time::sleep;

use crate::docker::{docker, run};
use crate::host::TestHost;
use crate::server::variable;

/// The collector, which goes when this is dropped.
struct Collector {
    name: String,
}

impl Collector {
    /// Starts one whose container is named after the scenario `name`.
    fn start(name: &str) -> Self {
        let collector = Self {
            name: format!("{}-collector-{name}", variable("KINHIN_LIVE_PREFIX")),
        };
        let config = "yaml:{receivers: {otlp: {protocols: {http: {endpoint: '0.0.0.0:4318'}, grpc: {endpoint: '0.0.0.0:4317'}}}}, \
            exporters: {debug: {verbosity: detailed}}, service: {pipelines: {metrics: {receivers: [otlp], exporters: [debug]}, \
            traces: {receivers: [otlp], exporters: [debug]}, logs: {receivers: [otlp], exporters: [debug]}}}}";
        let ports = ["--publish", "127.0.0.1::4317", "--publish", "127.0.0.1::4318"];
        let begin = ["run", "--detach", "--name", &collector.name];
        let image = variable("KINHIN_LIVE_COLLECTOR_IMAGE");
        docker(&[&begin[..], &ports, &[&image, "--config", config]].concat());
        collector
    }

    /// Where it listens on this machine.
    fn endpoint(&self, port: &str) -> String {
        format!("http://{}", docker(&["port", &self.name, port]).trim())
    }

    /// Everything it got so far. It prints that to its standard error.
    fn received(&self) -> String {
        run("sh", &["-c", &format!("docker logs {} 2>&1", self.name)]).unwrap()
    }

    fn has(&self, texts: &[&str]) -> bool {
        let received = self.received();
        texts.iter().all(|text| received.contains(text))
    }
}

impl Drop for Collector {
    fn drop(&mut self) {
        let _ = run("docker", &["rm", "--force", &self.name]);
    }
}

fn settings(protocol: &str, endpoint: &str) -> String {
    format!(
        "telemetry: {{enabled: true, protocol: {protocol}, endpoint: '{endpoint}', export_interval_seconds: 2, persist: true}}\n"
    )
}

/// The metrics, the trace and the log of a job arrive, over both protocols and also after the collector hung.
#[tokio::test(flavor = "multi_thread")]
#[ignore = "scripts/rust/live-test.sh runs it"]
async fn a_real_collector_gets_metrics_traces_and_logs() {
    for (name, protocol, port) in [("otlphttp", "http/protobuf", "4318"), ("otlpgrpc", "grpc", "4317")] {
        let host = TestHost::new(name, 1).await;
        let collector = Collector::start(name);
        host.add_config(&settings(protocol, &collector.endpoint(port)));
        host.repository.commit("works", &[("works", "sleep 12")]);
        let daemon = host.daemon().await;
        host.run_job("works").await;
        let running = ["Name: cicd.pipeline.run.active", "service.name: Str(kinhin)"];
        host.until("the collector has metrics", async || collector.has(&running))
            .await;

        docker(&["pause", &collector.name]);
        host.say("the collector hangs");
        host.until_ended("works", "success").await;
        host.until_empty().await;
        // Longer than an export takes to give up once.
        sleep(Duration::from_secs(5)).await;
        docker(&["unpause", &collector.name]);

        let ended = ["Name: kinhin.jobs.completed", "Name: cicd.pipeline.run.duration"];
        host.until("it has the job's metrics", async || collector.has(&ended))
            .await;
        host.until("it has the job's trace", async || {
            collector.has(&["ResourceSpans #0", "Span #0"])
        })
        .await;
        host.until("it has the log from when it hung", async || {
            collector.has(&["Body: Str(instance deleted)"])
        })
        .await;
        host.finish(daemon).await;
        assert!(
            !collector.received().contains(&host.repository.token),
            "the telemetry shows the token"
        );
    }
}
