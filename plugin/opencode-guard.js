// alpine-opencode-light guard for OpenCode (runs inside Alpine; loaded read-only from managed
// /etc/opencode/opencode.json, which users and projects cannot override). Plain JS on purpose.
//
// * every tool call -> slim broker policy (allow / deny; "ask" is fail-closed deny unless a
//   human grant was recorded) over a private Unix socket
// * each session -> minimal project context in the system prompt (NO personal/hardware info)
// * finished turns -> "idle" event
//
// Fails CLOSED: if the broker can't be reached or answers badly, the tool call is blocked.
// Free model usage is unaffected: model/provider calls are made by OpenCode, not gated here.
const SOCK = process.env.OPENCODE_LIGHT_SOCK || "/run/alpine-opencode-light/broker.sock";
const WORKSPACE = process.env.OPENCODE_LIGHT_WORKSPACE || undefined; // project we started in

async function hook(body, timeoutMs) {
  // Bun-style Unix-socket fetch (`unix`); OpenCode runs plugins on Bun. Socket path is private.
  const r = await fetch("http://localhost/v1/opencode-hook", {
    method: "POST",
    unix: SOCK,
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!r.ok) throw new Error(`broker: HTTP ${r.status}`);
  return r.json();
}

const context = new Map(); // sessionID -> context text (fetched once per session)

export const OpenCodeLightGuard = async ({ directory }) => ({
  "experimental.chat.system.transform": async (input, output) => {
    const id = input.sessionID ?? "";
    if (!context.has(id)) {
      const r = await hook({ event: "context", sessionID: id, cwd: directory }, 15_000).catch(() => undefined);
      context.set(id, typeof r?.context === "string" ? r.context : "");
    }
    if (context.get(id)) output.system.push(context.get(id));
  },
  "tool.execute.before": async (input, output) => {
    const args = output.args ?? {};
    let r;
    try {
      r = await hook(
        { event: "tool", tool: input.tool, args, sessionID: input.sessionID, cwd: directory, workspace: WORKSPACE },
        16 * 60_000,
      );
    } catch (e) {
      throw new Error(
        `alpine-opencode-light guard: broker unreachable (${e?.message ?? e}); blocked this ${input.tool} call for safety. Is the broker running?`,
      );
    }
    if (!r || r.decision !== "allow") throw new Error(String(r?.reason ?? "guard: blocked (malformed broker reply)"));
  },
  "chat.message": async (input, output) => {
    const prompt = (output.parts ?? []).filter((p) => p.type === "text").map((p) => p.text).join(" ");
    await hook({ event: "prompt", sessionID: input.sessionID, cwd: directory, prompt }, 60_000).catch(() => {});
  },
  event: async ({ event }) => {
    if (event?.type === "session.idle")
      await hook({ event: "idle", sessionID: event.properties?.sessionID, cwd: directory }, 10_000).catch(() => {});
    if (event?.type === "session.deleted") {
      context.delete(event.properties?.info?.id ?? "");
      await hook({ event: "end", sessionID: event.properties?.info?.id, cwd: directory }, 10_000).catch(() => {});
    }
  },
});
