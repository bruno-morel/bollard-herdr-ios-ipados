// Run on the host to confirm that Apple accepts one explicitly labelled sample.
// Reads credentials in-process. Never prints device tokens or notification keys.
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const helper = join(homedir(), "Library/Application Support/heeler/host-helper");
const relay = "http://127.0.0.1:18476";
const { encryptNotificationEnvelope } = await import(pathToFileURL(join(helper, "app/shared/notification-envelope.js")));
const registrations = JSON.parse(readFileSync(join(helper, "notifications.json"), "utf8"));
const devices = registrations.devices.filter(d => d.relay_url === relay && d.session === "default" && d.notify?.blocked);
if (devices.length !== 1) {
  console.error("Expected one registered Bollard device on this local relay. Found", devices.length);
  process.exit(1);
}
const device = devices[0];
const envelope = encryptNotificationEnvelope({
  paneId: "bollard-notification-test", agentKind: "codex", status: "blocked",
  project: "Bollard notification test", title: "Test only — no action needed",
  timestamp: Math.floor(Date.now() / 1000),
}, Buffer.from(device.key, "base64url"));
const res = await fetch(relay + "/push", {
  method: "POST", headers: { "content-type": "application/json" },
  body: JSON.stringify({ env: device.env, token: device.token, envelope, collapse: "bollard-test" }),
  signal: AbortSignal.timeout(12000),
});
const result = await res.json();
console.log("Apple response", res.status, result.apnsId ?? result.reason ?? result.error);
process.exitCode = res.ok && result.apnsId ? 0 : 1;
