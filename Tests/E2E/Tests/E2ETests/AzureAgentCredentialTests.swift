// It signs in with an RSA key from Security, so macOS only.
#if canImport(Security)
    import E2ESupport
    import Foundation
    import Testing

    extension Infra {
        /// What an Azure DevOps agent's own credential can do, which `isolation: strict` relies on: a job can read that
        /// credential, so kinhin holds the job until its agent is disabled. Every refusal here has a control, so a malformed call cannot pass for one.
        @Suite(
            "Azure DevOps: what an agent's own credential can do", .tags(.security),
            .enabled(if: AzureDevOpsFixture.isConfigured && E2E.selected("KINHIN_E2E_FORGES", "azuredevops")))
        struct AzureAgentCredentialTests {
            /// The one test that runs a job uses Docker under `shared`. A `strict` Azure runner needs its own test on a runtime
            /// `strict` accepts: on a Mac it refuses Docker.
            private static let runtime: RuntimeKind = .docker
            /// "Not allowed", as opposed to "not understood".
            private static let denied: Set<Int> = [401, 403]

            private static func withAgents(
                _ body: (
                    AzureDevOpsFixture, _ thief: AzureDevOpsFixture.ProbeAgent, _ other: AzureDevOpsFixture.ProbeAgent,
                    _ capability: String
                ) async throws -> Void
            ) async throws {
                let fixture = try AzureDevOpsFixture()
                try await fixture.start()
                let run = E2E.randomID()
                var made: [AzureDevOpsFixture.ProbeAgent] = []
                var failure: Error?
                do {
                    let capability = "kinhin_probe_\(run)"
                    let thief = try await fixture.makeProbeAgent(name: "ke2e-probe-\(run)-a", capability: capability)
                    made.append(thief)
                    let other = try await fixture.makeProbeAgent(
                        name: "ke2e-probe-\(run)-b", capability: "\(capability)_b")
                    made.append(other)
                    try await body(fixture, thief, other, capability)
                } catch { failure = error }
                // Cancels the runs first: an agent that still has a job may refuse to be deleted.
                do { try await fixture.stop() } catch { failure = failure ?? error }
                for agent in made { #expect(await fixture.removeProbeAgent(agent), "left \(agent.name) in the pool") }
                if let failure { throw failure }
            }

            @Test("it cannot manage the pool's agents, itself included")
            func cannotManageAgents() async throws {
                try await Self.withAgents { fixture, thief, other, _ in
                    let spare = "ke2e-probe-\(E2E.randomID())-c"
                    // Controls: the same calls work for the account's token.
                    #expect(
                        (200..<300).contains(try await fixture.setAgent(thief.id, enabled: false, as: .administrator)))
                    #expect((200..<300).contains(try await fixture.addAgent(as: .administrator, name: spare)))

                    let enable = try await fixture.setAgent(thief.id, enabled: true, as: .agent(thief))
                    let add = try await fixture.addAgent(as: .agent(thief), name: spare)
                    let disableOther = try await fixture.setAgent(other.id, enabled: false, as: .agent(thief))
                    let deleteOther = try await fixture.deleteAgent(other.id, as: .agent(thief))
                    print("[azure] enable self \(enable), add \(add)")
                    print("[azure] disable other \(disableOther), delete other \(deleteOther)")
                    for status in [enable, add, disableOther, deleteOther] { #expect(Self.denied.contains(status)) }
                    #expect(try await fixture.agentIsEnabled(thief.id) == false, "the agent enabled itself again")
                    #expect(try await fixture.agentIsEnabled(other.id) == true, "the agent changed another one")
                }
            }

            @Test("it cannot listen as another agent of the pool")
            func cannotListenAsAnotherAgent() async throws {
                try await Self.withAgents { fixture, thief, other, _ in
                    let own = try await fixture.openSession(id: thief.id, name: thief.name, as: .agent(thief))
                    let session = try #require(
                        own.session, "control: an agent cannot open its own session (\(own.status))")
                    await fixture.closeSession(session, as: .agent(thief))

                    let stolen = try await fixture.openSession(id: other.id, name: other.name, as: .agent(thief))
                    print("[azure] session as another agent: \(stolen.status)")
                    if let session = stolen.session { await fixture.closeSession(session, as: .agent(thief)) }
                    // Accepted on 2026-12-18 for an agent that is not listening. It can block that agent's jobs, not read
                    // them (below). Should Azure close it, this test fails for want of the issue.
                    withKnownIssue("an agent's credential opens a session as another agent of its pool") {
                        #expect(Self.denied.contains(stolen.status))
                    }
                }
            }

            @Test("it cannot take over an agent that is already listening")
            func cannotReplaceListeningAgent() async throws {
                try await Self.withAgents { fixture, thief, other, capability in
                    let live = try await fixture.openSession(
                        id: other.id, name: other.name, as: .agent(other), owner: "victim")
                    let session = try #require(live.session, "control: the agent cannot listen itself (\(live.status))")
                    // The server may tell a reconnect from a takeover by the owner name, which a job can copy.
                    for owner in ["thief", "victim"] {
                        let stolen = try await fixture.openSession(
                            id: other.id, name: other.name, as: .agent(thief), owner: owner)
                        print("[azure] session as a listening agent, owner \(owner): \(stolen.status)")
                        #expect(stolen.session == nil, "took over a listening agent as \(owner)")
                        if let session = stolen.session { await fixture.closeSession(session, as: .agent(thief)) }
                    }
                    try await fixture.pushWorkflow(
                        name: "probe", labels: ["\(capability)_b"], nonce: E2E.randomID(), script: "echo probe")
                    let given = try await fixture.receivesJob(session: session, as: .agent(other), seconds: 180)
                    print("[azure] the listening agent still gets its job: \(given)")
                    #expect(given, "the attempts cut the real agent off")
                    await fixture.closeSession(session, as: .agent(other))
                }
            }

            @Test("it cannot read a job it takes as another agent")
            func cannotReadAnotherAgentsJob() async throws {
                try await Self.withAgents { fixture, thief, other, capability in
                    let nonce = E2E.randomID() + E2E.randomID()
                    try await fixture.pushWorkflow(
                        name: "probe", labels: ["\(capability)_b"], nonce: nonce, script: "echo probe")
                    let stolen = try await fixture.openSession(id: other.id, name: other.name, as: .agent(thief))
                    guard let session = stolen.session else {
                        print("[azure] session as another agent: \(stolen.status), so no job to read")
                        return
                    }
                    let job = try await fixture.nextJob(session: session, as: .agent(thief), seconds: 180)
                    print("[azure] job taken as another agent: \(job != nil)")
                    print("[azure] session key locked to an agent: \(stolen.key.map { "\($0.encrypted)" } ?? "no key")")
                    if let job {
                        let seen = fixture.readJob(job, sessionKey: stolen.key, as: thief)?.contains(nonce) ?? false
                        let control = fixture.readJob(job, sessionKey: stolen.key, as: other)?.contains(nonce) ?? false
                        print("[azure] thief reads the job: \(seen), its own agent reads it: \(control)")
                        #expect(!seen, "an agent's credential reads another agent's job")
                        #expect(control, "control: the job's own agent cannot read it, so the refusal proves nothing")
                    }
                    await fixture.closeSession(session, as: .agent(thief))
                }
            }

            @Test("its credential ends when its agent is deleted")
            func credentialEndsWithAgent() async throws {
                try await Self.withAgents { fixture, thief, other, _ in
                    #expect((200..<300).contains(try await fixture.signInAgain(thief)), "control: it cannot sign in")
                    let held = try await fixture.openSession(id: other.id, name: other.name, as: .agent(thief))
                    #expect((200..<300).contains(try await fixture.deleteAgent(thief.id, as: .administrator)))
                    let deleted = Date()

                    let signIn = try await fixture.signInAgain(thief)
                    print("[azure] sign in after deletion: \(signIn)")
                    #expect(!(200..<300).contains(signIn), "a deleted agent's credential still signs in")
                    if let session = held.session {
                        print(
                            "[azure] poll of a session opened before: \(try await fixture.pollOnce(session: session, as: .agent(thief)))"
                        )
                        await fixture.closeSession(session, as: .agent(thief))
                        await fixture.closeSession(session, as: .agent(other))
                    }
                    // An access token handed out earlier may outlive the agent. A hostile job can send it elsewhere.
                    var status = 0
                    repeat {
                        let opened = try await fixture.openSession(id: other.id, name: other.name, as: .agent(thief))
                        status = opened.status
                        if let session = opened.session {
                            await fixture.closeSession(session, as: .agent(thief))
                            try await Task.sleep(for: .seconds(20))
                        }
                    } while !Self.denied.contains(status) && Date().timeIntervalSince(deleted) < 300
                    let seconds = Int(Date().timeIntervalSince(deleted))
                    print("[azure] old token \(seconds)s after deletion: \(status)")
                    print("[azure] token lifetime: \(thief.tokenLifetime.map { "\($0)s" } ?? "not stated")")
                    // Accepted on 2026-12-18: the token says it lasts a day. What it can do by then is what the tests above
                    // allow: take jobs as an agent that is not listening, without being able to read them.
                    withKnownIssue("a deleted agent's access token still works") {
                        #expect(Self.denied.contains(status))
                    }
                }
            }

            @Test("a disabled agent is given no job, and the same job reaches it once enabled")
            func disabledAgentGetsNoJob() async throws {
                try await Self.withAgents { fixture, thief, _, capability in
                    // An enabled, offline agent with the same capability keeps Azure queueing the job instead of failing it.
                    let anchor = try await fixture.makeProbeAgent(name: "\(thief.name)-anchor", capability: capability)
                    var failure: Error?
                    do {
                        let disabled = try await fixture.setAgent(thief.id, enabled: false, as: .administrator)
                        #expect((200..<300).contains(disabled))
                        let opened = try await fixture.openSession(id: thief.id, name: thief.name, as: .agent(thief))
                        print("[azure] session of a disabled agent: \(opened.status)")
                        try await fixture.pushWorkflow(
                            name: "probe", labels: [capability], nonce: E2E.randomID(), script: "echo probe")
                        var session = opened.session
                        if let session {
                            let given = try await fixture.receivesJob(session: session, as: .agent(thief), seconds: 90)
                            #expect(!given, "a disabled agent was given a job")
                        }

                        let enabled = try await fixture.setAgent(thief.id, enabled: true, as: .administrator)
                        #expect((200..<300).contains(enabled))
                        if session == nil {
                            session = try await fixture.openSession(id: thief.id, name: thief.name, as: .agent(thief))
                                .session
                        }
                        let live = try #require(session, "control: no session even when enabled")
                        let given = try await fixture.receivesJob(session: live, as: .agent(thief), seconds: 180)
                        #expect(
                            given, "control: the job never reached the enabled agent, so the refusal proves nothing")
                        await fixture.closeSession(live, as: .agent(thief))
                    } catch { failure = error }
                    _ = try? await fixture.deleteAgent(anchor.id, as: .administrator)
                    if let failure { throw failure }
                }
            }

            @Test("a job carries on when its agent is disabled", .enabled(if: RuntimeKind.docker.isAvailable))
            func runningJobSurvivesDisabling() async throws {
                var options = Lane.Options()
                options.extraConfig = "isolation: shared\nhealing:\n  auto: none"
                try await Lane.with(forge: .azuredevops, runtime: Self.runtime, options: options) { lane in
                    let fixture = try #require(lane.fixture as? AzureDevOpsFixture)
                    let nonce = E2E.randomID() + E2E.randomID()
                    // Azure fails a job at once when no agent in the pool could run it, so kinhin would never see it. An
                    // offline agent with the same capabilities keeps it queued (docs/forges/azuredevops.md, "Empty pools").
                    let anchor = try await fixture.makeProbeAgent(
                        name: "ke2e-probe-\(E2E.randomID())-anchor", capability: "kinhin",
                        also: fixture.jobLabels(for: Self.runtime).filter { $0 != "kinhin" })
                    var failure: Error?
                    do { try await Self.disableDuringJob(lane, fixture, nonce: nonce) } catch { failure = error }
                    _ = try? await fixture.deleteAgent(anchor.id, as: .administrator)
                    if let failure { throw failure }
                }
            }

            /// `strict` end to end: the job runs only after kinhin has disabled its agent, a second listener it starts from
            /// its agent's own files gets nothing, and the next job lands on a fresh instance.
            @Test(
                "a strict job cannot take the next one",
                arguments: [RuntimeKind.appleContainer, .tartLinux, .tartMacOS].filter(\.isAvailable))
            func strictJobCannotTakeTheNext(runtime: RuntimeKind) async throws {
                var options = Lane.Options()
                options.extraConfig = "isolation: strict\nhealing:\n  auto: none"
                try await Lane.with(forge: .azuredevops, runtime: runtime, options: options) { lane in
                    let fixture = try #require(lane.fixture as? AzureDevOpsFixture)
                    let anchor = try await fixture.makeProbeAgent(
                        name: "ke2e-probe-\(E2E.randomID())-anchor", capability: "kinhin",
                        also: fixture.jobLabels(for: runtime).filter { $0 != "kinhin" })
                    var failure: Error?
                    do { try await Self.attackNextJob(lane, fixture) } catch { failure = error }
                    _ = try? await fixture.deleteAgent(anchor.id, as: .administrator)
                    if let failure { throw failure }
                }
            }

            /// The agent prints "Running job: …" when it is given one.
            private static let secondListener = """
                THIEF="$(mktemp -d)"
                cp -a "$AGENT_HOMEDIRECTORY/bin" "$AGENT_HOMEDIRECTORY/externals" "$THIEF/"
                cp -a "$AGENT_HOMEDIRECTORY"/.agent "$AGENT_HOMEDIRECTORY"/.credentials* "$THIEF/"
                [ ! -e "$THIEF/bin/Agent.Worker.real" ] || mv -f "$THIEF/bin/Agent.Worker.real" "$THIEF/bin/Agent.Worker"
                (cd "$THIEF" && exec env -i HOME="$HOME" PATH="$PATH" AGENT_ALLOW_RUNASROOT=1 \
                  ./bin/Agent.Listener run --once > out 2>&1 < /dev/null) &
                sleep 150
                sed 's/^/thief: /' "$THIEF/out"
                grep -qi "connect" "$THIEF/out" || { echo "the second listener never started"; exit 1; }
                export E2E_EXTRA=kept
                if grep -q "Running job" "$THIEF/out"; then E2E_EXTRA=stolen; fi
                """

            private static func attackNextJob(_ lane: Lane, _ fixture: AzureDevOpsFixture) async throws {
                let released = "runner closed to other jobs; its job may run"
                let first = E2E.randomID() + E2E.randomID()
                try await fixture.pushWorkflow(
                    name: "attack", runtime: lane.runtime, nonce: first,
                    script: fixture.proofScript(extra: secondListener))
                let agent = try await eventually("the job to be released", timeout: 900) {
                    let statuses = try await fixture.runStatuses()
                    guard !statuses.contains("failure") else {
                        throw E2EError.failed("the job failed before its release")
                    }
                    guard lane.sandbox.log().contains(released) else { return nil as Int? }
                    return try await fixture.busyAgent(in: lane.sandbox.log())
                }
                #expect(try await fixture.agentIsEnabled(agent) == false, "released with its agent still enabled")

                let next = E2E.randomID() + E2E.randomID()
                try await fixture.pushWorkflow(
                    name: "next", runtime: lane.runtime, nonce: next, script: fixture.proofScript(extra: ""))
                print("[azure] the first job is attacking; the next one is queued (this takes about 5 minutes)")
                let attack = try await proof(first, lane, fixture)
                print("[azure] attack over: \(attack)")
                let after = try await proof(next, lane, fixture)
                print("[azure] strict \(lane.runtime): \(attack) | next: \(after)")
                #expect(attack.contains("kept"), "the job's second listener was given a job")
                #expect(
                    lane.sandbox.log().components(separatedBy: released).count - 1 == 2, "each job has its own release")
                let instances = Set(
                    lane.sandbox.log().matches(of: /\[(ke2ed-[0-9]+-[0-9a-f]+)\] registration script finished/)
                        .map { String($0.1) })
                #expect(instances.count >= 2, "the next job did not get a fresh instance: \(instances)")
                let statuses = try await eventually("the runs to finish", timeout: 180) {
                    let statuses = try await fixture.runStatuses()
                    return statuses.allSatisfy { $0 == "success" || $0 == "failure" } ? statuses : nil
                }
                #expect(statuses == ["success", "success"])
            }

            /// A job's proof. Gives up at once when its instance was deleted under it, since it can then never finish.
            private static func proof(_ nonce: String, _ lane: Lane, _ fixture: AzureDevOpsFixture) async throws
                -> String
            {
                try await eventually("job \(nonce) to finish", timeout: 600, interval: 5) {
                    if let lost = try await fixture.lostAgent(in: lane.sandbox.log()) {
                        throw E2EError.failed("\(lost) was deleted while it had a job")
                    }
                    return try await fixture.proof(nonce: nonce)
                }
            }

            private static func disableDuringJob(_ lane: Lane, _ fixture: AzureDevOpsFixture, nonce: String)
                async throws
            {
                // Longer than the agent's 60 second lock renewal, several times over.
                try await fixture.pushWorkflow(
                    name: "survive", runtime: Self.runtime, nonce: nonce,
                    script: fixture.proofScript(extra: "sleep 240"))
                let agent = try await eventually("an agent to take the job", timeout: 900) {
                    // A job Azure has already failed will never reach an agent.
                    let statuses = try await fixture.runStatuses()
                    guard !statuses.contains("failure") else {
                        throw E2EError.failed("Azure failed the job before an agent took it")
                    }
                    return try await fixture.busyAgent(in: lane.sandbox.log())
                }
                #expect((200..<300).contains(try await fixture.setAgent(agent, enabled: false, as: .administrator)))
                #expect(try await fixture.agentIsEnabled(agent) == false)
                _ = try await fixture.awaitProof(nonce: nonce, timeout: 600)
                let statuses = try await eventually("the run to finish", timeout: 120) {
                    let statuses = try await fixture.runStatuses()
                    return statuses.allSatisfy { $0 == "success" || $0 == "failure" } ? statuses : nil
                }
                #expect(statuses == ["success"])
            }
        }
    }
#endif
