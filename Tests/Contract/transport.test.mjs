// docs/rpc-protocol.md sections 1, 2, 3 and 6: framing, the envelope, errors and connection limits.
import assert from "node:assert/strict";
import { connect } from "node:net";
import { after, before, describe, test } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";
import { decode, exchange, makeSandbox, referenceNow } from "./harness.mjs";

const UNDECODABLE = { error: "undecodable request", id: -1, ok: false };
const base64 = (text) => Buffer.from(text).toString("base64");
let daemon;

before(async () => {
  daemon = await (await makeSandbox()).start();
});
after(() => daemon.close());

const send = async (line, options) => {
  const raw = await exchange(daemon.socket, line, options);
  return raw === "" ? "" : decode(raw);
};

/** Opens a connection and resolves once connected, retrying a refusal: the listen backlog is short. */
async function open() {
  for (;;) {
    const socket = connect(daemon.socket);
    const connected = await new Promise((done) => {
      socket.once("connect", () => done(true));
      socket.once("error", () => done(false));
    });
    if (connected) {
      socket.on("error", () => {});
      socket.closed_ = new Promise((done) => socket.once("close", () => done(Date.now())));
      socket.received = "";
      socket.on("data", (data) => (socket.received += data));
      return socket;
    }
    await sleep(20);
  }
}

describe("envelope", () => {
  test("ping answers pong, protocol 1, a version and its capabilities within a 2 s deadline", async () => {
    const reply = await daemon.call("ping", undefined, { timeout: 2000, id: 42 });
    assert.equal(reply.ok, true);
    assert.equal(reply.id, 42);
    assert.deepEqual(Object.keys(reply.payload).sort(), ["capabilities", "pong", "protocol", "version"]);
    assert.equal(reply.payload.pong, true);
    assert.equal(reply.payload.protocol, 1);
    assert.match(reply.payload.version, /^\d+\.\d+\.\d+/);
    for (const method of ["ping", "status", "logs", "drain", "bench_status"]) assert.ok(reply.payload.capabilities.includes(method), method);
    assert.equal(new Set(reply.payload.capabilities).size, reply.payload.capabilities.length);
  });

  // The first clients sent this line and read only `ok`; it must keep working whatever `ping` gains.
  test("a first-protocol client still sees a live daemon", async () => {
    const reply = await send('{"id":1,"method":"ping"}\n');
    assert.equal(reply.ok, true);
    assert.equal(reply.id, 1);
  });

  test("unknown request fields are ignored, and so is a payload a method takes none of", async () => {
    const reply = await send(JSON.stringify({ id: 7, method: "ping", extra: true, payload: base64("[1]") }) + "\n");
    assert.equal(reply.ok, true);
    assert.equal(reply.id, 7);
  });

  test("a request ended by closing the write side needs no newline", async () => {
    const socket = await open();
    socket.end(JSON.stringify({ id: 8, method: "ping" }));
    await socket.closed_;
    assert.equal(decode(socket.received, 8).ok, true);
  });

  for (const [name, line] of [
    ["an unknown method", '{"id":1,"method":"nope"}'],
    ["text that is not JSON", "ping"],
    ["a missing id", '{"method":"ping"}'],
    ["a missing method", '{"id":1}'],
    ["a string id", '{"id":"1","method":"ping"}'],
    ["a payload that is a nested object", '{"id":1,"method":"status","payload":{"includeUsage":false}}'],
    ["a payload that is not base64", '{"id":1,"method":"status","payload":"%%%"}'],
  ]) {
    test(`${name} is undecodable`, async () => {
      assert.deepEqual(await send(line + "\n"), UNDECODABLE);
    });
  }
});

describe("malformed payloads", () => {
  const hints = {
    delete_vm: 'expected {"id": "..."}',
    pipeline_detail: 'expected {"id": "..."}',
    pipeline_log: 'expected {"id": "...", "jobID": "..."}',
    requeue_queued_jobs: 'expected {"forge": "github"}',
    skip_queued_jobs: 'expected {"forge": "github"}',
    pin_queued_job: 'expected {"id": "..."}',
    unpin_queued_job: 'expected {"id": "..."}',
    replace_token: 'expected {"pat": "..."}',
    replace_gitea_token: 'expected {"token": "..."}',
    replace_forgejo_token: 'expected {"token": "..."}',
    replace_account_token: 'expected {"account": "...", "token": "..."}',
    bench_start: "expected benchmark options",
    healing_approve: 'expected {"id": "..."}',
    healing_dismiss: 'expected {"id": "..."}',
  };
  for (const [method, hint] of Object.entries(hints)) {
    test(`${method} answers its hint for a wrong or absent payload`, async () => {
      for (const payload of [{ wrong: 1 }, undefined]) {
        const reply = await daemon.call(method, payload);
        assert.equal(reply.ok, false);
        assert.equal(reply.error, hint);
        assert.equal(reply.payload, undefined);
      }
    });
  }

  test("an unknown forge id gets the same hint", async () => {
    const reply = await daemon.call("requeue_queued_jobs", { forge: "nope" });
    assert.equal(reply.error, 'expected {"forge": "github"}');
  });

  test("an optional payload that does not decode reads as absent", async () => {
    const status = await daemon.call("status", { includeUsage: "no" }, { validate: false });
    assert.ok(status.payload.host, "usage is sampled, as with no payload");
    const bench = await daemon.call("bench_status", { runID: 1 }, { validate: false });
    assert.match(bench.error, /no benchmark run/);
  });
});

describe("limits", () => {
  test("a connection past the 32nd is closed without an answer", async () => {
    const held = [];
    try {
      for (let i = 0; i < 32; i++) held.push(await open());
      await sleep(300);
      const extra = await exchange(daemon.socket, '{"id":1,"method":"ping"}\n', { timeout: 3000 });
      assert.equal(extra, "");
    } finally {
      for (const socket of held) socket.destroy();
    }
    await sleep(300);
    assert.equal((await daemon.call("ping")).ok, true, "slots are freed");
  });

  test("a request line must arrive within 10 s of the accept, however it trickles", { timeout: 20_000 }, async () => {
    const started = Date.now();
    const silent = await open();
    const trickle = await open();
    const timer = setInterval(() => trickle.write(" "), 500);
    try {
      for (const socket of [silent, trickle]) {
        const closed = (await socket.closed_) - started;
        assert.ok(closed > 9000 && closed < 13_000, `closed after ${closed} ms`);
        assert.equal(socket.received, "");
      }
    } finally {
      clearInterval(timer);
    }
  });

  test("a request line over 1,000,000 bytes is closed without an answer", async () => {
    assert.equal(await send("x".repeat(1_100_000), { timeout: 5000 }), "");
  });

  test("a request just under the limit is read", async () => {
    const request = { id: 3, method: "ping", pad: "x".repeat(990_000) };
    assert.equal((await send(JSON.stringify(request) + "\n")).ok, true);
  });
});

describe("encoding", () => {
  test("payload dates are seconds since 2001 and nil fields are omitted", async () => {
    const status = await daemon.status({ includeUsage: false });
    assert.ok(Math.abs(status.updatedAt - referenceNow()) < 120, `updatedAt ${status.updatedAt}`);
    assert.ok(!JSON.stringify(status).includes(":null"));
    const logs = (await daemon.call("logs")).payload;
    assert.ok(Math.abs(logs.at(-1).timestamp - referenceNow()) < 120);
  });

  test("the implementation's own client reads the daemon", async () => {
    const { stdout } = await daemon.cli("status", "--json");
    assert.ok(JSON.parse(stdout));
  });
});
