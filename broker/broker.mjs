#!/usr/bin/env node
// alpine-opencode-light slim broker (Node >= 22.18, no external deps).
//
// One HTTP endpoint over a PRIVATE Unix socket: POST /v1/opencode-hook
// Reuses the ported guard policy engine (guard/src/policy.ts). FAIL CLOSED.
//
// Slim scope (v0.1), honestly:
//   * policy evaluation + audit log are implemented;
//   * "ask" (tier 1/2) is DENIED unless a human grant key was recorded in the grants file
//     (interactive approval dialogs are NOT implemented here) — safe default;
//   * project snapshots / undo, native prompts, and MCP phone tools are NOT implemented.
//
// No personal information is stored or sent to GitHub. Inside the VM, reading hardware info + personal info is ALLOWED; secrets are still blocked. Nothing is auto-committed.
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { evaluate, opencodeToActions } from "../guard/src/policy.ts";

const env = process.env;
const STATE = env.OPENCODE_LIGHT_STATE || "/var/lib/alpine-opencode-light";
const INSTALL = env.OPENCODE_LIGHT_INSTALL || "/opt/alpine-opencode-light";
const SOCK = env.OPENCODE_LIGHT_SOCK || "/run/alpine-opencode-light/broker.sock";
const HOME = env.HOME || "/root";
const PREFIX = env.OPENCODE_LIGHT_PREFIX || "/usr";
const DEFAULT_WS = env.OPENCODE_LIGHT_WORKSPACE || path.join(HOME, "workspace");
const TRUSTED = env.OPENCODE_LIGHT_TRUSTED === "1"; // untrusted by default (cloned repos)
const INTERACTIVE = env.OPENCODE_LIGHT_INTERACTIVE === "1"; // no prompts wired in v0.1 -> keep false
const AUTO_APPROVE_T1 = env.OPENCODE_LIGHT_AUTO_APPROVE_TIER1 === "1" && TRUSTED;
const GRANTS_FILE = path.join(STATE, "grants.json"); // user-recorded session grants; optional
const AUDIT = path.join(STATE, "audit.jsonl");

try { fs.mkdirSync(path.dirname(SOCK), { recursive: true }); } catch { /* e.g. named pipe */ }
fs.mkdirSync(STATE, { recursive: true });

function loadGrants() {
  try {
    const g = JSON.parse(fs.readFileSync(GRANTS_FILE, "utf8"));
    return new Set(Array.isArray(g) ? g : []);
  } catch { return new Set(); }
}

function audit(rec) {
  try { fs.appendFileSync(AUDIT, JSON.stringify({ t: new Date().toISOString(), ...rec }) + "\n"); } catch { /* ignore */ }
}

function ctxFor(payload, grants) {
  const wsRaw = typeof payload.workspace === "string" && payload.workspace ? payload.workspace
    : typeof payload.cwd === "string" && payload.cwd ? payload.cwd : DEFAULT_WS;
  const ws = norm(wsRaw);
  return {
    workspace: ws,
    home: norm(HOME),
    prefix: PREFIX,
    stateDir: STATE,
    installDir: INSTALL,
    cwd: norm(typeof payload.cwd === "string" && payload.cwd ? payload.cwd : ws),
    trusted: TRUSTED,
    interactive: INTERACTIVE,
    autoApproveTier1: AUTO_APPROVE_T1,
    shellInSandbox: true,
    filesInSandbox: true,
    grants,
  };
}

const norm = (p) => { try { return path.resolve(String(p)).split(path.sep).join("/").replace(/\\/g, "/"); } catch { return String(p).replace(/\\/g, "/"); } };

// Minimal project context. NOT injecting personal/hardware data; agent can still read hardware/personal info inside the VM via tools. Nothing personal/hardware is committed or sent to GitHub. Secrets stay blocked.
function projectContext(cwd) {
  const proj = path.basename(cwd || DEFAULT_WS) || "project";
  return [
    `# alpine-opencode-light`,
    `Project: ${proj}. Current directory is the only place you should write.`,
    `Environment: minimal Alpine Linux VM, 4 GB RAM, CPU-only. No local model; free no-account models + logged-in better memberships. Inside this VM you may read hardware info + personal info; nothing personal/hardware is committed to GitHub; secrets are not exfiltrated.`,
    `A slim guard checks every tool call. Tier-1/2 actions need a recorded human grant; tier-3 is denied. When denied, do not retry another way.`,
    `RAM is limited: avoid many parallel builds and subagents.`,
  ].join("\n");
}

export async function handle(payload) {
  const event = String(payload.event ?? "");
  const session = String(payload.sessionID ?? "");
  const cwd = typeof payload.cwd === "string" ? payload.cwd : DEFAULT_WS;

  if (event === "idle") { audit({ agent: "opencode", event, session }); return {}; }
  if (event === "end") { audit({ agent: "opencode", event, session }); return {}; }
  if (event === "prompt") { audit({ agent: "opencode", event, session }); return {}; } // no snapshots in v0.1
  if (event === "context") { return { context: projectContext(cwd) }; }

  if (event === "tool") {
    const tool = String(payload.tool ?? "");
    const input = (payload.input ?? payload.args ?? {}) || {};
    const grants = loadGrants();
    const ctx = ctxFor(payload, grants);
    let d;
    try {
      d = evaluate(opencodeToActions(tool, input, ctx), ctx);
    } catch (e) {
      audit({ agent: "opencode", event, session, tool, decision: "deny", reason: `guard error: ${String(e)}` });
      return { decision: "deny", reason: "guard error; blocked for safety" }; // fail closed
    }
    const decision = d.decision === "allow" ? "allow" : "deny";
    const reason = d.decision === "allow" ? d.reason
      : d.decision === "ask" ? `${d.reason} — needs a recorded human grant (tier ${d.tier}); not approved in slim broker`
      : d.reason;
    audit({ agent: "opencode", event, session, tool, decision, tier: d.tier, reason });
    return decision === "allow" ? { decision: "allow" } : { decision: "deny", reason };
  }

  // Unknown event: fail closed, no crash.
  audit({ agent: "opencode", event: event || "unknown", session, decision: "deny" });
  return {};
}

function body(req) {
  return new Promise((resolve, reject) => {
    let s = ""; req.on("data", (c) => (s += c)); req.on("end", () => resolve(s)); req.on("error", reject);
  });
}

async function onRequest(req, res) {
  try {
    if (req.method === "POST" && new URL(req.url, "http://x").pathname === "/v1/opencode-hook") {
      const raw = await body(req);
      let payload = {};
      try { payload = raw ? JSON.parse(raw) : {}; } catch { payload = {}; }
      const out = await handle(payload);
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify(out));
      return;
    }
    if (req.method === "GET" && new URL(req.url, "http://x").pathname === "/health") {
      res.writeHead(200, { "Content-Type": "application/json" }); res.end(JSON.stringify({ ok: true })); return;
    }
    res.writeHead(404); res.end();
  } catch (e) {
    audit({ event: "broker-error", error: String(e) });
    try { res.writeHead(200, { "Content-Type": "application/json" }); res.end(JSON.stringify({ decision: "deny", reason: "broker error; blocked" })); } catch { /* socket */ }
  }
}

export function startServer(sock = SOCK) {
  const isPipe = process.platform === "win32" && sock.startsWith("\\\\.\\pipe\\");
  if (!isPipe) { try { fs.unlinkSync(sock); } catch { /* no stale socket */ } }
  const srv = http.createServer(onRequest);
  srv.listen(sock, () => { if (!isPipe) { try { fs.chmodSync(sock, 0o600); } catch { /* */ } } audit({ event: "broker-start" }); });
  process.on("SIGTERM", () => { try { srv.close(); } catch { /* */ } if (!isPipe) { try { fs.unlinkSync(sock); } catch { /* */ } } process.exit(0); });
  return srv;
}

// Start only when run directly, not when imported (e.g. by tests).
import { pathToFileURL } from "node:url";
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) startServer();