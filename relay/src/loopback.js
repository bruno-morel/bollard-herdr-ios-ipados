// JumpBox can send to Apple directly. The HTTP listener is local to the host.
import { createServer } from "node:http";
import { connect } from "node:http2";
import { readFileSync, statSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { createRelay } from "./worker.js";

export const loopbackPort = 18476;

export function sendToApple(address, { headers, body }) {
  const url = new URL(address);
  if (!["https://api.push.apple.com", "https://api.sandbox.push.apple.com"].includes(url.origin)) {
    throw new Error("Unexpected APNs endpoint");
  }
  return new Promise((resolve, reject) => {
    const client = connect(url.origin);
    const timer = setTimeout(() => fail(new Error("APNs timed out")), 9000);
    function fail(error) { clearTimeout(timer); client.destroy(); reject(error); }
    client.on("error", fail);
    const stream = client.request({ ":method": "POST", ":path": url.pathname, ...headers });
    let status, id, text = "";
    stream.on("response", (reply) => { status = reply[":status"]; id = reply["apns-id"]; });
    stream.setEncoding("utf8");
    stream.on("data", (chunk) => { text += chunk; if (text.length > 8192) fail(new Error("Oversized APNs reply")); });
    stream.on("error", fail);
    stream.on("end", () => {
      clearTimeout(timer);
      client.close();
      if (!Number.isInteger(status)) return fail(new Error("Missing APNs response"));
      resolve(new Response(text || null, { status, headers: id ? { "apns-id": id } : {} }));
    });
    stream.end(body);
  });
}

export function loopbackServer(env, send = sendToApple) {
  const relay = createRelay(send);
  return createServer({ requestTimeout: 12000, headersTimeout: 10000 }, async (req, res) => {
    // A web page must not be able to use a local provider via DNS rebinding or CORS.
    if (!/^127\.0\.0\.1:\d+$/.test(req.headers.host ?? "") || req.headers.origin) {
      res.writeHead(403).end(); return;
    }
    if (req.method !== "POST" || req.url !== "/push") { res.writeHead(404).end(); return; }
    if (req.headers["content-type"]?.split(";")[0] !== "application/json") { res.writeHead(415).end(); return; }
    try {
      let size = 0;
      const chunks = [];
      for await (const chunk of req) {
        size += chunk.length;
        if (size > 8192) { res.writeHead(413).end(); return; }
        chunks.push(chunk);
      }
      const response = await relay.fetch(new Request("http://127.0.0.1/push", {
        method: "POST", body: Buffer.concat(chunks),
      }), env);
      res.writeHead(response.status, Object.fromEntries(response.headers)).end(await response.text());
    } catch {
      res.writeHead(502).end();
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const key = process.env.APNS_KEY_FILE;
  if (!key || (statSync(key).mode & 0o077) !== 0) throw new Error("Missing owner-only APNs key file");
  const env = { ...process.env, APNS_KEY_P8: readFileSync(key, "utf8") };
  if (!env.APNS_TEAM_ID || !env.APNS_KEY_ID || !env.APNS_TOPIC) throw new Error("Missing Apple push configuration");
  loopbackServer(env).listen(loopbackPort, "127.0.0.1");
}
