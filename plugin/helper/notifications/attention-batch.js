// One event-driven attention clock per Bollard installation on this host. Disk
// holds only digests and timestamps. Live records supply wording and eligibility.
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { join } from "node:path";

export const QUIET_MS = 7 * 60_000;
const digest = (...values) => createHash("sha256").update(JSON.stringify(values)).digest("hex");
export const deviceID = device => digest(device.env, device.token);
export const requestID = (...parts) => digest(...parts);

export function attentionBatch(directory, {
  now = Date.now, interval = QUIET_MS, schedule = (run, ms) => setTimeout(run, ms).unref(), cancel = clearTimeout,
  log = () => {},
} = {}) {
  const folder = join(directory, "state", "notify");
  const path = join(folder, "bollard-attention-v1.json");
  let saved = {};
  try { saved = JSON.parse(readFileSync(path, "utf8")).devices ?? {}; } catch { /* first run */ }
  const devices = new Map();
  function persist() {
    mkdirSync(folder, { recursive: true, mode: 0o700 });
    const tmp = path + ".tmp-" + process.pid;
    writeFileSync(tmp, JSON.stringify({ devices: saved }), { mode: 0o600 });
    renameSync(tmp, path);
  }
  function state(id) {
    if (!devices.has(id)) {
      const data = saved[id] ??= { last: 0, pending: {} };
      devices.set(id, { data, live: new Map(), timer: null, busy: false, retry: 0 });
    }
    return devices.get(id);
  }
  function arm(s) {
    if (s.busy || s.timer != null || ![...s.live.keys()].some(k => s.data.pending[k])) return;
    s.timer = schedule(() => {
      s.timer = null;
      return flush(s).catch(err => { log("Attention delivery deferred: " + err.message); });
    }, Math.max(0, s.data.last + interval - now(), s.retry - now()));
  }
  async function flush(s) {
    if (s.busy) return;
    if (now() < Math.max(s.data.last + interval, s.retry)) { arm(s); return; }
    s.busy = true;
    try {
      const pending = [], all = [];
      for (const [k, get] of s.live) {
        const entry = get();
        if (!entry) { delete s.data.pending[k]; s.live.delete(k); continue; }
        all.push(entry);
        if (s.data.pending[k] === entry.signature) pending.push([k, entry]);
      }
      if (pending.length) {
        const first = pending[0][1];
        const n = all.length, streams = new Set(all.map(i => i.stream)).size;
        await first.send(n, streams);
        s.data.last = now();
        s.retry = 0;
        for (const [k, entry] of pending) {
          if (s.data.pending[k] === entry.signature) delete s.data.pending[k];
        }
      }
      persist();
    } catch (error) {
      s.retry = now() + 30_000;
      throw error;
    } finally { s.busy = false; arm(s); }
  }
  return {
    observe(device, key, signature, fresh, lookup) {
      const s = state(device);
      s.live.set(key, lookup);
      if (fresh && s.data.pending[key] !== signature) {
        s.data.pending[key] = signature;
        persist();
      } else if (s.data.pending[key] && s.data.pending[key] !== signature) {
        delete s.data.pending[key]; persist();
      }
      arm(s);
    },
    remove(key) {
      for (const s of devices.values()) {
        s.live.delete(key);
        if (s.data.pending[key]) { delete s.data.pending[key]; persist(); }
        if (s.timer != null && ![...s.live.keys()].some(k => s.data.pending[k])) {
          cancel(s.timer); s.timer = null;
        }
      }
    },
  };
}
