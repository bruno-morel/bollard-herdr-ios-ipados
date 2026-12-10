import { test } from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync } from "node:crypto";
import { once } from "node:events";
import { loopbackServer } from "../src/loopback.js";

test("the private relay signs for the Bollard sandbox topic and forwards the opaque envelope", async (t) => {
  const key = generateKeyPairSync("ec", { namedCurve: "P-256" }).privateKey;
  const env = { APNS_TEAM_ID: "TESTTEAM", APNS_KEY_ID: "TESTKEY", APNS_TOPIC: "io.example.bollard",
    APNS_KEY_P8: key.export({ type: "pkcs8", format: "pem" }) };
  const sent = [];
  const server = loopbackServer(env, async (url, request) => {
    sent.push({ url, request });
    return new Response(null, { status: 200, headers: { "apns-id": "fixture-id" } });
  });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => new Promise(resolve => server.close(resolve)));
  const endpoint = "http://127.0.0.1:" + server.address().port + "/push";
  const options = { method: "POST", headers: { "content-type": "application/json" },
    body: JSON.stringify({ env: "sandbox", token: "ab".repeat(32), envelope: "opaque" }) };
  const res = await fetch(endpoint, options);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).apnsId, "fixture-id");
  assert.match(sent[0].url, /^https:\/\/api\.sandbox\.push\.apple\.com\//);
  assert.equal(sent[0].request.headers["apns-topic"], env.APNS_TOPIC);
  assert.match(sent[0].request.headers.authorization, /^bearer /);
  assert.equal(JSON.parse(sent[0].request.body).envelope, "opaque");
  assert.equal((await fetch(endpoint, { ...options, headers: { ...options.headers, origin: "https://example.org" } })).status, 403);
  assert.equal(sent.length, 1);
});
