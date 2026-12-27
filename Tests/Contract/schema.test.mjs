// docs/schema/rpc.schema.json against the daemon. Every other file's calls are validated as they are made (see `call`
// in harness.mjs); this one checks the method table and that the validator rejects what it should.
import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { makeSandbox } from "./harness.mjs";
import { exchangeProblems, schema, violations } from "./schema.mjs";

let daemon;
before(async () => {
  daemon = await makeSandbox();
  await daemon.start();
});
after(() => daemon.close());

describe("method table", () => {
  test("names exactly the methods the daemon advertises, at the protocol it speaks", async () => {
    const ping = (await daemon.call("ping")).payload;
    // The one method for a single system: only a Mac asks an administrator for this.
    const isHere = (method) => method !== "allow_own_user_sandbox" || process.platform === "darwin";
    assert.deepEqual(Object.keys(schema["x-methods"]).filter(isHere).sort(), [...ping.capabilities].sort());
    assert.equal(schema["x-protocol"], ping.protocol);
  });

  test("every request and response type exists", () => {
    for (const [method, entry] of Object.entries(schema["x-methods"])) {
      for (const key of ["request", "response"]) {
        if (entry[key]) assert.ok(schema.$defs[entry[key]], `${method} ${key}: ${entry[key]}`);
      }
    }
  });

  test("a method answers only what the table says", async () => {
    for (const method of ["status", "healing_status", "telemetry_status", "logs", "ping"]) {
      const reply = await daemon.call(method);
      assert.deepEqual(exchangeProblems(method, undefined, reply), []);
      assert.ok(schema["x-methods"][method].response, method);
    }
    assert.deepEqual(exchangeProblems("start", undefined, { ok: true }), []);
    assert.notDeepEqual(exchangeProblems("start", undefined, { ok: true, payload: {} }), []);
    assert.notDeepEqual(exchangeProblems("status", undefined, { ok: true }), []);
  });
});

describe("validator", () => {
  test("rejects a removed required key, a retyped key and an unknown key in the daemon's own status", async () => {
    const status = (await daemon.call("status")).payload;
    assert.deepEqual(violations("FleetStatus", status), []);
    const without = { ...status };
    delete without.records;
    assert.match(violations("FleetStatus", without).join(), /records: required/);
    assert.notDeepEqual(violations("FleetStatus", { ...status, desired: "2" }), []);
    assert.notDeepEqual(violations("FleetStatus", { ...status, extra: 1 }), []);
    assert.deepEqual(violations("FleetStatus", { ...status, extra: 1 }, { strict: false }), []);
  });

  test("envelope: payload is base64 text, an error comes with ok:false", () => {
    assert.deepEqual(violations("RPCRequest", { id: 1, method: "status", payload: "e30=" }), []);
    assert.notDeepEqual(violations("RPCRequest", { id: 1, method: "status", payload: {} }), []);
    assert.notDeepEqual(violations("RPCRequest", { id: 1, method: "nope" }), []);
    assert.notDeepEqual(violations("RPCResponse", { id: 1, ok: false }), []);
    assert.deepEqual(violations("RPCResponse", { id: -1, ok: false, error: "undecodable request" }), []);
  });

  test("dates: reference-date numbers, except bench_status's ISO 8601 strings", () => {
    assert.deepEqual(violations("LogEntry", { seq: 1, timestamp: 800000000.5, level: "info", component: "c", message: "m" }), []);
    assert.notDeepEqual(violations("LogEntry", { seq: 1, timestamp: "2026-01-01T00:00:00Z", level: "info", component: "c", message: "m" }), []);
    assert.deepEqual(violations("ISO8601Date", "2026-01-01T00:00:00Z"), []);
    assert.notDeepEqual(violations("ISO8601Date", 800000000.5), []);
  });
});
