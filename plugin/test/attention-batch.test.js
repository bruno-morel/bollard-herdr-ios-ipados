import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { test } from "node:test";
import { attentionBatch, QUIET_MS } from "../helper/notifications/attention-batch.js";

function setup(t) {
  const dir = mkdtempSync(join(tmpdir(), "bollard-batch-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  let now = 1_000_000;
  const jobs = new Map(), sends = [];
  const batch = () => attentionBatch(dir, { now: () => now, schedule(fn, ms) {
    const key = Symbol(); jobs.set(key, { at: now + ms, fn }); return key;
  }, cancel: id => jobs.delete(id) });
  const add = (b, k, stream = k, fresh = true, d = "duo", signature = k) =>
    b.observe(d, k, signature, fresh, () => ({ signature, stream, send: async (q, s) => sends.push([now,d,q,s]) }));
  async function advance(ms) {
    const end = now + ms;
    while (jobs.size) {
      const [id, next] = [...jobs].sort((a,b) => a[1].at-b[1].at)[0];
      if (next.at > end) break;
      now = next.at; jobs.delete(id); await next.fn();
    }
    now = end;
  }
  return { batch, add, advance, sends, jobs };
}
test("first alert, one seven-minute digest, answered helpers excluded and unchanged questions never repeat", async t => {
  const {batch,add,advance,sends} = setup(t), b = batch();
  add(b,"a"); await advance(0); add(b,"b","a"); add(b,"c"); add(b,"d"); b.remove("d");
  await advance(QUIET_MS-1); assert.equal(sends.length,1);
  await advance(1); assert.deepEqual(sends[1],[1_420_000,"duo",3,2]);
  add(b,"b","a",false); await advance(QUIET_MS*2); assert.equal(sends.length,2);
});
test("independent devices, replacement and resolution before deadline", async t => {
  const {batch,add,advance,sends} = setup(t), b = batch();
  add(b,"a"); await advance(0); add(b,"a","a",true,"duo","new");
  add(b,"q","q",true,"ipad"); await advance(0);
  b.remove("a"); await advance(QUIET_MS); assert.deepEqual(sends.map(x=>x[1]),["duo","ipad"]);
});
test("remaining delay and pending requests survive helper restart without an extra ping", async t => {
  const {batch,add,advance,sends,jobs} = setup(t);
  const before = batch(); add(before,"a"); await advance(0); add(before,"b"); await advance(1000); jobs.clear();
  const after = batch(); add(after,"a","a",false); add(after,"b","b",false);
  await advance(QUIET_MS-1001); assert.equal(sends.length,1);
  await advance(1); assert.equal(sends.length,2); assert.equal(sends[1][2],2);
});
