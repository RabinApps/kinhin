#if os(macOS)
    import XCTest

    @testable import KinhinKit

    /// `docs/schema/rpc.schema.json` is what a Rust or Dart port generates its wire types from, so it has to match
    /// what the Swift daemon really writes and reads: it is generated from the Swift types, the checked-in copy must
    /// be current, every sample the real encoders write must validate (objects closed, so an unlisted key fails), and
    /// a payload with a key removed or retyped must not. `Tests/Contract` validates the real daemon's answers too.
    ///
    /// Regenerate the checked-in file with
    /// `KINHIN_UPDATE_RPC_SCHEMA=1 swift test --filter RPCSchemaTests`.
    final class RPCSchemaTests: XCTestCase {
        private static let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        private static let schemaFile = root.appendingPathComponent("docs/schema/rpc.schema.json")

        private func exported() -> SchemaValue { RPCSchemaExport.export().schema }

        private func validator() -> SchemaValidator { SchemaValidator(schema: exported(), strict: true) }

        private func encode(_ sample: any Encodable, _ dates: RPCSchemaExport.Dates) throws -> SchemaValue {
            let encoder = JSONEncoder()
            if dates == .iso8601 { encoder.dateEncodingStrategy = .iso8601 }
            return try SchemaValue(json: encoder.encode(sample))
        }

        func testCheckedInSchemaIsTheExportedOne() throws {
            let (schema, problems) = RPCSchemaExport.export()
            XCTAssertEqual(problems, [])
            let text = try schema.json(pretty: true) + "\n"
            if ProcessInfo.processInfo.environment["KINHIN_UPDATE_RPC_SCHEMA"] == "1" {
                try text.write(to: Self.schemaFile, atomically: true, encoding: .utf8)
            }
            let checkedIn = try String(contentsOf: Self.schemaFile, encoding: .utf8)
            XCTAssertEqual(
                checkedIn, text, "regenerate with KINHIN_UPDATE_RPC_SCHEMA=1 swift test --filter RPCSchemaTests")
        }

        /// A method without a contract does not compile (`RPCSchemaSamples.contract(for:)` is exhaustive); this keeps
        /// the file's table in step with the enum and with what `ping` advertises.
        func testEveryMethodHasAnEntry() throws {
            let methods = try XCTUnwrap(exported().object?["x-methods"]?.object)
            XCTAssertEqual(Set(methods.keys), Set(RPCMethod.allCases.map(\.rawValue)))
            XCTAssertEqual(Set(methods.keys), Set(try XCTUnwrap(PingReply().capabilities)))
            let defs = try XCTUnwrap(exported().object?["$defs"]?.object)
            for method in RPCMethod.allCases {
                let entry = try XCTUnwrap(methods[method.rawValue]?.object, method.rawValue)
                XCTAssertEqual(entry["gated"], .bool(method.mutatesFleet), method.rawValue)
                for key in ["request", "response"] {
                    if let name = entry[key]?.string { XCTAssertNotNil(defs[name], "\(method.rawValue) \(key)") }
                }
            }
        }

        /// What the doc's section 4 says each method takes and answers.
        func testMethodTableMatchesTheDocument() throws {
            let methods = try XCTUnwrap(exported().object?["x-methods"]?.object)
            let expected: [String: (request: String?, response: String?)] = [
                "ping": (nil, "PingReply"), "status": ("StatusRequest", "FleetStatus"),
                "start": (nil, nil), "stop": (nil, nil), "pause": (nil, nil), "resume": (nil, nil),
                "drain": (nil, nil), "undrain": (nil, nil), "cancel_tasks": (nil, nil),
                "delete_vm": ("VMDeleteRequest", nil),
                "pipeline_detail": ("VMDeleteRequest", "PipelineDetail"),
                "pipeline_log": ("PipelineLogRequest", "PipelineLog"),
                "requeue_queued_jobs": ("ForgeJobsRequest", nil), "skip_queued_jobs": ("ForgeJobsRequest", nil),
                "pin_queued_job": ("QueuedJobRequest", nil), "unpin_queued_job": ("QueuedJobRequest", nil),
                "replace_token": ("TokenReplaceRequest", nil),
                "replace_gitea_token": ("GiteaTokenReplaceRequest", nil),
                "replace_forgejo_token": ("ForgejoTokenReplaceRequest", nil),
                "replace_account_token": ("AccountTokenReplaceRequest", nil),
                "reload_config": (nil, nil), "logs": (nil, "LogEntries"),
                "bench_start": ("BenchmarkOptions", "BenchStartReply"),
                "bench_status": ("BenchStatusRequest", "BenchmarkRunStatus"),
                "bench_cancel": ("BenchStatusRequest", nil),
                "healing_status": (nil, "HealingSnapshot"),
                "healing_approve": ("HealingEventRequest", nil), "healing_dismiss": ("HealingEventRequest", nil),
                "telemetry_status": (nil, "TelemetryStatus"),
            ]
            XCTAssertEqual(Set(expected.keys), Set(methods.keys))
            for (name, want) in expected {
                XCTAssertEqual(methods[name]?.object?["request"]?.string, want.request, name)
                XCTAssertEqual(methods[name]?.object?["response"]?.string, want.response, name)
            }
        }

        func testEverySampleTheSwiftCodeEncodesValidates() throws {
            let validator = validator()
            for (name, sample, dates) in RPCSchemaSamples.all {
                XCTAssertEqual(validator.errors(in: try encode(sample, dates), definition: name), [], name)
            }
        }

        /// A nil optional is omitted on the wire, so the schema must not require it.
        func testMinimalInstancesValidate() throws {
            let validator = validator()
            var bareRecord = VMRecord(id: "kinhin-1")
            bareRecord.error = nil
            var status = FleetStatus(records: [bareRecord])
            status.alerts = [FleetStatusAlert(source: "reconcile", message: "x")]
            status.queuedJobs = [FleetJobsReport.Entry(name: "build", forge: "work")]
            status.healing = HealingSnapshot(
                enabled: false, automatic: false, advisor: nil,
                events: [
                    HealingEvent(
                        signal: HealingSignal(kind: .fleetIdle, detail: "d"), remediation: nil, source: .playbook,
                        outcome: .surfaced, detail: "d")
                ])
            status.host = HostUsage(memoryUsedGB: 1, memoryTotalGB: 2)
            status.records[0].usage = ResourceUsage()
            status.records[0].runningJobs = [RunningJobStamp(runner: "r", job: "j")]
            let bareRun = BenchmarkRunStatus(
                runID: "b", state: .running, progress: BenchmarkProgress(), startedAt: Date(), elapsedSeconds: 0)
            let bareSuite = BenchmarkSuiteResult(name: "boot", runtime: "tart", status: .skipped)
            let samples: [(String, any Encodable, RPCSchemaExport.Dates)] = [
                ("FleetStatus", status, .reference),
                ("PingReply", PingReply(protocolVersion: nil, version: nil, capabilities: nil), .reference),
                ("TelemetryStatus", TelemetryStatus.disabled, .reference),
                ("BenchmarkOptions", BenchmarkOptions(), .reference),
                ("StatusRequest", Daemon.StatusRequest(includeUsage: true), .reference),
                ("PipelineLogRequest", Daemon.PipelineLogRequest(id: "a", jobID: "b", stepIndex: nil), .reference),
                ("QueuedJobRequest", Daemon.QueuedJobRequest(id: "a"), .reference),
                ("BenchStatusRequest", Daemon.BenchStatusRequest(runID: nil), .reference),
                (
                    "PipelineDetail",
                    PipelineDetail(
                        forge: .github, title: "t", state: .pending,
                        jobs: [
                            PipelineJob(
                                id: "1", name: "n", state: .pending, steps: [PipelineStep(name: "s", state: .pending)])
                        ]),
                    .reference
                ),
                ("PipelineLog", PipelineLog(text: "", scope: .job), .reference),
                ("BenchmarkRunStatus", bareRun, .iso8601),
                ("BenchmarkSuiteResult", bareSuite, .iso8601),
                ("RPCRequest", RPCRequest(id: 1, method: .ping), .reference),
                ("RPCResponse", RPCResponse(id: -1, ok: false, error: "undecodable request"), .reference),
                ("RPCResponse", RPCResponse(id: 1, ok: true), .reference),
            ]
            for (name, sample, dates) in samples {
                XCTAssertEqual(validator.errors(in: try encode(sample, dates), definition: name), [], name)
            }
        }

        func testDatesAreTheDocumentedEncodings() throws {
            let validator = validator()
            // A reference-date number is not an ISO string and the other way round: bench_status differs from the rest.
            let log = try encode(RPCSchemaSamples.logEntry, .reference)
            XCTAssertEqual(validator.errors(in: log, definition: "LogEntry"), [])
            var asText = try XCTUnwrap(log.object)
            asText["timestamp"] = "2026-01-01T00:00:00Z"
            XCTAssertNotEqual(validator.errors(in: .object(asText), definition: "LogEntry"), [])
            let run = try encode(RPCSchemaSamples.benchmarkRunStatus, .iso8601)
            XCTAssertEqual(validator.errors(in: run, definition: "BenchmarkRunStatus"), [])
            var asNumber = try XCTUnwrap(run.object)
            asNumber["startedAt"] = .double(800_000_000.5)
            XCTAssertNotEqual(validator.errors(in: .object(asNumber), definition: "BenchmarkRunStatus"), [])
            // The envelope's payload is base64 text.
            let envelope = try encode(RPCSchemaSamples.response, .reference)
            XCTAssertEqual(envelope.object?["payload"], .string("e30="))
            var nested = try XCTUnwrap(envelope.object)
            nested["payload"] = .object([:])
            XCTAssertNotEqual(validator.errors(in: .object(nested), definition: "RPCResponse"), [])
            nested["payload"] = .string("not base64!")
            XCTAssertNotEqual(validator.errors(in: .object(nested), definition: "RPCResponse"), [])
        }

        func testFailedResponseNeedsAnError() throws {
            let validator = validator()
            let failed = SchemaValue.object(["id": .int(1), "ok": .bool(false)])
            XCTAssertNotEqual(validator.errors(in: failed, definition: "RPCResponse"), [])
        }

        /// Removing any required key, or retyping any key, of any sample must make it invalid.
        func testMutatedPayloadsAreRejected() throws {
            let validator = validator()
            let defs = try XCTUnwrap(exported().object?["$defs"]?.object)
            for (name, sample, dates) in RPCSchemaSamples.all {
                let value = try encode(sample, dates)
                guard let object = value.object else { continue }
                let required = Set(defs[name]?.object?["required"]?.array?.compactMap(\.string) ?? [])
                for (key, item) in object {
                    var removed = object
                    removed[key] = nil
                    let errors = validator.errors(in: .object(removed), definition: name)
                    XCTAssertEqual(errors.isEmpty, !required.contains(key), "\(name) without \(key): \(errors)")
                    var retyped = object
                    switch item {
                    case .string: retyped[key] = .int(1)
                    default: retyped[key] = .string("x")
                    }
                    XCTAssertNotEqual(
                        validator.errors(in: .object(retyped), definition: name), [], "\(name).\(key) retyped")
                }
                var extra = object
                extra["unlisted"] = true
                XCTAssertNotEqual(validator.errors(in: .object(extra), definition: name), [], "\(name) unlisted key")
            }
        }

        func testNestedMutationsAreRejected() throws {
            let validator = validator()
            let status = try encode(RPCSchemaSamples.fleetStatus, .reference)
            func mutate(_ path: [String], _ change: (inout SchemaValue) -> Void) -> [String] {
                func apply(_ value: SchemaValue, _ rest: ArraySlice<String>) -> SchemaValue {
                    guard let head = rest.first else {
                        var copy = value
                        change(&copy)
                        return copy
                    }
                    if head == "0", let items = value.array {
                        return .array([apply(items[0], rest.dropFirst())] + items.dropFirst())
                    }
                    guard var object = value.object, let inner = object[head] else { return value }
                    object[head] = apply(inner, rest.dropFirst())
                    return .object(object)
                }
                return validator.errors(in: apply(status, path[...]), definition: "FleetStatus")
            }
            XCTAssertEqual(mutate(["records"]) { _ in }, [])
            XCTAssertNotEqual(mutate(["records", "0", "phase"]) { $0 = "asleep" }, [])
            XCTAssertNotEqual(mutate(["records", "0", "usage", "cpuPercent"]) { $0 = "high" }, [])
            XCTAssertNotEqual(mutate(["forges", "0", "forge"]) { $0 = "svn" }, [])
            XCTAssertNotEqual(mutate(["queuedJobs", "0", "name"]) { $0 = .null }, [])
            XCTAssertNotEqual(mutate(["healing", "events", "0", "outcome"]) { $0 = "lost" }, [])
            XCTAssertNotEqual(mutate(["queueByRepo", "acme/api"]) { $0 = "three" }, [])
            XCTAssertNotEqual(mutate(["host", "memoryTotalGB"]) { $0 = .null }, [])
        }
    }
#endif
