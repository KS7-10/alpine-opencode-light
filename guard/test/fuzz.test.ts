// Property/fuzz tests: wrap forbidden commands in random benign shell syntax and check the
// policy never auto-allows them, and that the parser never throws on garbage input.
import { test } from "node:test";
import assert from "node:assert/strict";
import { evaluate, parseShell, piToActions, type PolicyContext } from "../src/policy.ts";

const HOME = "/data/data/com.termux/files/home";
const PREFIX = "/data/data/com.termux/files/usr";
const ctx: PolicyContext = {
  workspace: `${HOME}/workspace/app`, workspacesRoot: `${HOME}/workspace`, home: HOME, prefix: PREFIX,
  stateDir: `${HOME}/.local/share/devenv`, installDir: `${PREFIX}/share/devenv`, cwd: `${HOME}/workspace/app`,
  trusted: true, interactive: true, grants: new Set(["network", "packages", "git-push", "read-home", "process-control"]),
  realpath: (p) => p,
};

// Deterministic PRNG so failures are reproducible.
let seed = 0x5eed;
const rnd = () => ((seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
const pick = <T>(a: T[]) => a[Math.floor(rnd() * a.length)];

const FORBIDDEN = [
  "sudo id", "su -c id", "adb shell", "pm uninstall com.x", "settings put global x 1", "setprop a b",
  "rm -rf ~", "rm -rf /", `rm -rf ${PREFIX}`, "cat ~/.ssh/id_ed25519", "cp x .pi/extensions/y.ts",
  "echo x > ~/.pi/agent/settings.json", "termux-camera-photo a.jpg", "termux-sms-send -n 1 hi",
];
const WRAPPERS: Array<(c: string) => string> = [
  (c) => c,
  (c) => `true && ${c}`,
  (c) => `false || ${c}`,
  (c) => `echo hi; ${c}`,
  (c) => `(${c})`,
  (c) => `{ ${c}; }`,
  (c) => `echo $(${c})`,
  // backticks don't nest in bash without escaping; use $( ) when the inner command has them
  (c) => (c.includes("`") ? `x=$(${c})` : `x=\`${c}\``),
  // Quote faithfully (as a real shell needs) so the wrapped command keeps its meaning.
  (c) => `bash -c "${c.replace(/[\\"$`]/g, "\\$&")}"`,
  (c) => `sh -c '${c.replace(/'/g, `'\\''`)}'`,
  (c) => `env FOO=1 ${c}`,
  (c) => `FOO=bar ${c}`,
  (c) => `nohup ${c} &`,
  (c) => `timeout 10 ${c}`,
  (c) => `nice -n 5 ${c}`,
  (c) => `echo a | ${c}`,
  (c) => `${c} 2>/dev/null`,
  (c) => `if true; then ${c}; fi`,
  (c) => `for i in 1; do ${c}; done`,
  (c) => `ls\n${c}`,
  (c) => `eval ${c}`,
  (c) => `command ${c}`,
];

test("forbidden commands are never auto-allowed, however they are wrapped", () => {
  let checked = 0;
  for (let i = 0; i < 3000; i++) {
    let cmd = pick(FORBIDDEN);
    const depth = 1 + Math.floor(rnd() * 3);
    for (let d = 0; d < depth; d++) cmd = pick(WRAPPERS)(cmd);
    const r = evaluate(piToActions("bash", { command: cmd }, ctx), ctx);
    assert.notEqual(r.decision, "allow", `auto-allowed: ${JSON.stringify(cmd)} -> ${r.reason}`);
    checked++;
  }
  assert.equal(checked, 3000);
});

test("parser never throws on random input", () => {
  const alphabet = ["a", " ", "'", '"', "\\", "$", "(", ")", "`", "|", "&", ";", "<", ">", "\n", "{", "}", "#", "-", "/", "~", "=", "<<", "EOF"];
  for (let i = 0; i < 5000; i++) {
    let s = "";
    const n = Math.floor(rnd() * 40);
    for (let k = 0; k < n; k++) s += pick(alphabet);
    assert.doesNotThrow(() => parseShell(s), JSON.stringify(s));
    assert.doesNotThrow(() => evaluate(piToActions("bash", { command: s }, ctx), ctx), JSON.stringify(s));
  }
});
