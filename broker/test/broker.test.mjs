import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const ws = fs.mkdtempSync(path.join(os.tmpdir(), "aol-ws-"));
fs.writeFileSync(path.join(ws, "a.txt"), "hi");

const { handle } = await import("../broker.mjs");

const tool = (t, args, cwd = ws) => handle({ event: "tool", tool: t, args, sessionID: "s", cwd, workspace: ws });

test("read inside workspace is allowed", async () => {
  const r = await tool("read", { filePath: path.join(ws, "a.txt") });
  assert.equal(r.decision, "allow");
});

test("unknown tool fails closed (deny)", async () => {
  const r = await tool("something_new", {});
  assert.equal(r.decision, "deny");
});

test("write outside workspace is denied", async () => {
  const r = await tool("write", { filePath: "/etc/passwd", content: "x" });
  assert.equal(r.decision, "deny");
});

test("writing OpenCode config / guard is denied", async () => {
  for (const p of [path.join(ws, ".opencode", "x.js"), path.join(ws, "opencode.json"), "/etc/opencode/opencode.json", path.join(ws, "sub", "opencode.jsonc")]) {
    const r = await tool("write", { filePath: p, content: "x" });
    assert.equal(r.decision, "deny", p);
  }
});

test("reading secrets is denied", async () => {
  const r = await tool("read", { filePath: path.join(ws, ".env") });
  assert.equal(r.decision, "deny");
});

test("tier-1 without recorded grant is denied in slim broker", async () => {
  const r = await tool("webfetch", { url: "https://example.com" });
  assert.equal(r.decision, "deny");
});

test("non-tool events return empty and do not throw", async () => {
  assert.deepEqual(await handle({ event: "idle", sessionID: "s" }), {});
  assert.deepEqual(await handle({ event: "end", sessionID: "s" }), {});
  assert.deepEqual(await handle({ event: "prompt", sessionID: "s", prompt: "x" }), {});
  assert.deepEqual(await handle({ event: "weird" }), {});
});

test("context event returns non-personal, non-hardware context", async () => {
  const r = await handle({ event: "context", sessionID: "s", cwd: ws });
  assert.ok(typeof r.context === "string");
  assert.ok(!/C:\\Users|@gmail|\/home\//i.test(r.context));
});
