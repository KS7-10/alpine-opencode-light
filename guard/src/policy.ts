// DevEnv guard policy engine.
//
// One place that decides what an agent (pi + local Qwen, pi + Claude, or Claude Code) may do.
// Pure logic: no pi / Claude Code imports, so it is unit-testable on any machine and shared by
// the pi extension (direct import) and the broker (Claude Code hook over HTTP).
//
// Tiers (see PLAN.md §3):
//   0 free            – allow, logged
//   1 ask once        – ask; approval can be remembered for the session (grant keys)
//   2 ask every time  – ask; never remembered
//   3 never           – deny; the model cannot unlock it
//
// IMPORTANT: shell-string analysis is a UX layer, not the security boundary. Agent shell
// commands execute inside the proot jail (distro/bin/devenv-jail) that only sees the workspace.
// This file's job for `exec` is to catch honest mistakes early and route risky-but-legit
// actions to the user.
//
// Written as erasable TypeScript so Node (>=22.6 strip-types) and pi (jiti) both load it as-is.

import * as fs from "node:fs";
import * as path from "node:path";

const P = path.posix;

export type Tier = 0 | 1 | 2 | 3;
export type Verdict = "allow" | "ask" | "deny";

export interface Decision {
  decision: Verdict;
  tier: Tier;
  reason: string;
  /** Tier-1 grant keys; if the user approves "for this session", remember these. */
  grantKeys: string[];
}

export interface PolicyContext {
  /** Absolute workspace root the agent is working in (realpath). */
  workspace: string;
  /** Root that contains all workspaces (e.g. ~/workspace). Optional. */
  workspacesRoot?: string;
  home: string;
  /** Termux $PREFIX (or "/usr" in the jail). */
  prefix: string;
  /** DevEnv state dir: keys, audit log, snapshots. */
  stateDir: string;
  /** DevEnv install dir (guard, broker, configs). */
  installDir: string;
  /** Optional shared-storage folder the agent may export to. */
  exportDir?: string;
  /** Current working directory for relative paths. */
  cwd: string;
  /** Is this workspace trusted? Untrusted turns tier 1 into tier 2. */
  trusted: boolean;
  /** Can a human answer a prompt right now? If not, "ask" becomes "deny". */
  interactive: boolean;
  /** Session grants already approved by the user. */
  grants?: ReadonlySet<string>;
  /**
   * Owner opt-in ("autoApprove" in devenv.json): in TRUSTED workspaces, tier-1 actions run without
   * asking. Untrusted content (cloned repos) still asks; tier 2/3 are unchanged.
   */
  autoApproveTier1?: boolean;
  /** Shell commands execute inside the disposable DevEnv sandbox (true for both pi and Claude Code). */
  shellInSandbox?: boolean;
  /** File tools also run inside the sandbox (Claude Code). */
  filesInSandbox?: boolean;
  /** Injected for tests; defaults to a realpath that tolerates missing tails. */
  realpath?: (p: string) => string;
}

// ---------------------------------------------------------------------------------------------
// Actions
// ---------------------------------------------------------------------------------------------

export type Action =
  | { kind: "read"; path: string }
  | { kind: "write"; path: string }
  | { kind: "list"; path: string }
  | { kind: "exec"; command: string }
  | { kind: "network"; target: string; grant?: string }
  | { kind: "device"; capability: string }
  | { kind: "other"; name: string; tier: Tier; reason: string };

interface Finding {
  tier: Tier;
  reason: string;
  grant?: string;
}

const t0 = (reason = "ok"): Finding => ({ tier: 0, reason });

// ---------------------------------------------------------------------------------------------
// Paths
// ---------------------------------------------------------------------------------------------

export function defaultRealpath(p: string): string {
  // Resolve symlinks on the longest existing prefix, keep the non-existent tail.
  let cur = p;
  const tail: string[] = [];
  for (;;) {
    try {
      const rp = fs.realpathSync(cur);
      return tail.length ? P.join(rp.split(path.sep).join("/"), ...tail.reverse()) : rp.split(path.sep).join("/");
    } catch {
      const parent = P.dirname(cur);
      if (parent === cur) return p;
      tail.push(P.basename(cur));
      cur = parent;
    }
  }
}

export function resolvePath(p: string, ctx: PolicyContext): string {
  let s = p.trim();
  if (s === "~" || s.startsWith("~/")) s = ctx.home + s.slice(1);
  s = s.replace(/^\$HOME(?=\/|$)/, ctx.home).replace(/^\$\{HOME\}(?=\/|$)/, ctx.home);
  s = s.replace(/^\$PREFIX(?=\/|$)/, ctx.prefix).replace(/^\$\{PREFIX\}(?=\/|$)/, ctx.prefix);
  s = s.replace(/\\/g, "/");
  const driveAbs = /^[A-Za-z]:\//.test(s); // dev/test hosts only; Android paths are POSIX
  const abs = P.isAbsolute(s) || driveAbs ? P.normalize(s) : P.join(ctx.cwd, s); // cwd is absolute
  return (ctx.realpath ?? defaultRealpath)(abs);
}

const within = (p: string, root: string | undefined): boolean =>
  !!root && (p === root || p.startsWith(root.endsWith("/") ? root : root + "/"));

const SECRET_BASENAMES: RegExp[] = [
  /^\.env(\.(?!example$|sample$|template$|dist$)[\w.-]+)?$/i,
  /\.(pem|key|p12|pfx|keystore|jks|ppk|kdbx)$/i,
  /^id_(rsa|ed25519|ecdsa|dsa)$/,
  /^\.?(git-credentials|netrc|pgpass)$/,
  /^credentials(\.json)?$/i,
  /^auth\.json$/,
  /^\.credentials\.json$/,
  /^api_key$/,
];

function isSecret(p: string, ctx: PolicyContext): boolean {
  const h = ctx.home;
  const secretDirs = [
    `${h}/.ssh`, `${h}/.gnupg`, `${h}/.aws`, `${h}/.config/gh`, `${h}/.docker`,
    `${h}/.pi/agent/auth.json`, `${h}/.claude/.credentials.json`, `${ctx.stateDir}/keys`,
  ];
  if (secretDirs.some((d) => within(p, d))) return true;
  const base = P.basename(p);
  if (base.endsWith(".pub")) return false;
  return SECRET_BASENAMES.some((re) => re.test(base));
}

/** Writing here would let the agent change its own rules or break the environment. */
function isProtected(p: string, ctx: PolicyContext): boolean {
  const segs = p.split("/");
  if (segs.includes(".pi")) return true; // pi settings + auto-loaded extensions, anywhere
  // OpenCode config + auto-loaded plugins, anywhere (project .opencode/, opencode.json[c]).
  if (segs.includes(".opencode") || /^opencode\.jsonc?$/.test(segs[segs.length - 1] ?? "")) return true;
  if (within(p, `${ctx.home}/.config/opencode`) || within(p, "/etc/opencode")) return true;
  const ci = segs.lastIndexOf(".claude");
  if (ci >= 0) {
    const rest = segs.slice(ci + 1).join("/");
    if (/^(settings(\.local)?\.json|hooks(\/.*)?|managed-settings\.json)$/.test(rest)) return true;
  }
  if (within(p, `${ctx.home}/.termux`)) return true;
  if (within(p, ctx.stateDir) || within(p, ctx.installDir)) return true;
  if (within(p, "/etc/claude-code")) return true;
  // $PREFIX is Termux's "system", except $PREFIX/tmp which is Termux's TMPDIR.
  if (within(p, ctx.prefix) && !within(p, `${ctx.prefix}/tmp`)) return true;
  return false;
}

const RC_FILES = [".bashrc", ".bash_profile", ".profile", ".zshrc", ".zprofile", ".inputrc", ".tmux.conf"];
const isRcFile = (p: string, ctx: PolicyContext) => RC_FILES.some((f) => p === `${ctx.home}/${f}`);

const SYSTEM_READ_OK = ["/system", "/proc", "/sys", "/vendor", "/apex", "/dev/null", "/usr", "/bin", "/lib", "/opt", "/tmp", "/etc"];

function inWorkspace(p: string, ctx: PolicyContext) {
  return within(p, ctx.workspace);
}

function readFinding(p: string, ctx: PolicyContext): Finding {
  if (isSecret(p, ctx)) return { tier: 3, reason: `reading secrets is blocked (${p})` };
  if (inWorkspace(p, ctx)) return t0("workspace read");
  if (within(p, ctx.prefix) || SYSTEM_READ_OK.some((r) => within(p, r))) return t0("read-only system path");
  if (within(p, ctx.exportDir)) return t0("export folder");
  if (within(p, ctx.workspacesRoot)) return { tier: 1, reason: `read another project (${p})`, grant: "read-other-projects" };
  if (within(p, ctx.home)) return { tier: 1, reason: `read outside the workspace (${p})`, grant: "read-home" };
  return { tier: 1, reason: `read outside the workspace (${p})`, grant: "read-storage" };
}

function writeFinding(p: string, ctx: PolicyContext, fromShell = false): Finding {
  if (isSecret(p, ctx)) return { tier: 3, reason: `writing secret files is blocked (${p})` };
  // Protected rules always win, wherever the file is (even under /tmp).
  if (isProtected(p, ctx)) {
    const why = within(p, ctx.prefix) ? "system packages: use the package tool so it can be rolled back" : "protected environment/guard config";
    return { tier: 3, reason: `write blocked: ${why} (${p})` };
  }
  if (isRcFile(p, ctx)) return { tier: 2, reason: `edit shell startup file ${p}` };
  if (inWorkspace(p, ctx)) return t0("workspace write (snapshotted)");
  if (within(p, "/tmp") || within(p, `${ctx.prefix}/tmp`)) return t0("temp write");
  if (within(p, ctx.exportDir)) return { tier: 1, reason: `write to export folder (${p})`, grant: "write-export" };
  if (within(p, ctx.home)) return { tier: 2, reason: `write outside the workspace (${p})` };
  // Shell commands run in the disposable sandbox: its own system dirs (/usr/local, /etc…) are
  // not the phone's. Ask once instead of forbidding (devenv-jail reset restores it).
  if ((fromShell && ctx.shellInSandbox) || ctx.filesInSandbox) return { tier: 1, reason: `change the sandbox's own system files (${p})`, grant: "sandbox-system" };
  return { tier: 3, reason: `write outside allowed areas (${p})` };
}

// ---------------------------------------------------------------------------------------------
// Shell analysis (best effort, conservative)
// ---------------------------------------------------------------------------------------------

interface SimpleCommand {
  words: string[];
  redirectsOut: string[];
  pipedInto?: boolean; // receives stdin from a pipe
  pipesOut?: boolean;
}

/** Tokenise a shell string into simple commands. Command substitutions are returned separately. */
export function parseShell(src: string): { commands: SimpleCommand[]; substitutions: string[] } {
  const commands: SimpleCommand[] = [];
  const substitutions: string[] = [];
  let words: string[] = [];
  let redirs: string[] = [];
  let word = "";
  let inWord = false;
  let pendingRedirect = false;
  let pipedInto = false;

  const endWord = () => {
    if (!inWord) return;
    if (pendingRedirect) {
      redirs.push(word);
      pendingRedirect = false;
    } else words.push(word);
    word = "";
    inWord = false;
  };
  const endCmd = (pipe: boolean) => {
    endWord();
    if (words.length || redirs.length) {
      commands.push({ words, redirectsOut: redirs, pipedInto, pipesOut: pipe });
    }
    words = [];
    redirs = [];
    pipedInto = pipe;
  };
  const readBalanced = (i: number, open: string, close: string): [string, number] => {
    let depth = 1;
    let j = i;
    let q: string | null = null;
    for (; j < src.length; j++) {
      const c = src[j];
      if (q) {
        if (c === "\\" && q === '"') j++;
        else if (c === q) q = null;
        continue;
      }
      if (c === "'" || c === '"') q = c;
      else if (c === open) depth++;
      else if (c === close && --depth === 0) break;
    }
    return [src.slice(i, j), j];
  };

  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (c === "\\") {
      if (src[i + 1] === "\n") { i++; continue; }
      word += src[i + 1] ?? "";
      inWord = true;
      i++;
    } else if (c === "'") {
      const j = src.indexOf("'", i + 1);
      const end = j < 0 ? src.length : j;
      word += src.slice(i + 1, end);
      inWord = true;
      i = end;
    } else if (c === '"') {
      let j = i + 1;
      for (; j < src.length && src[j] !== '"'; j++) {
        if (src[j] === "\\") { word += src[j + 1] ?? ""; j++; continue; }
        if (src[j] === "$" && src[j + 1] === "(") {
          const [inner, k] = readBalanced(j + 2, "(", ")");
          substitutions.push(inner);
          word += "$(...)";
          j = k;
          continue;
        }
        if (src[j] === "`") {
          const k = src.indexOf("`", j + 1);
          substitutions.push(src.slice(j + 1, k < 0 ? src.length : k));
          j = k < 0 ? src.length : k;
          continue;
        }
        word += src[j];
      }
      inWord = true;
      i = j;
    } else if (c === "$" && src[i + 1] === "(") {
      const [inner, k] = readBalanced(i + 2, "(", ")");
      substitutions.push(inner);
      word += "$(...)";
      inWord = true;
      i = k;
    } else if (c === "`") {
      const k = src.indexOf("`", i + 1);
      substitutions.push(src.slice(i + 1, k < 0 ? src.length : k));
      word += "$(...)";
      inWord = true;
      i = k < 0 ? src.length : k;
    } else if (c === "<" && src[i + 1] === "(") {
      const [inner, k] = readBalanced(i + 2, "(", ")");
      substitutions.push(inner);
      i = k;
    } else if (c === "#" && !inWord) {
      while (i < src.length && src[i] !== "\n") i++;
      endCmd(false);
    } else if (c === " " || c === "\t") {
      endWord();
    } else if (c === "\n" || c === ";" || c === "(" || c === ")" || c === "{" && !inWord || c === "}" && !inWord) {
      endCmd(false);
    } else if (c === "&") {
      if (src[i + 1] === "&") i++;
      else if (src[i + 1] === ">") { endWord(); pendingRedirect = true; i++; if (src[i + 1] === ">") i++; continue; }
      endCmd(false);
    } else if (c === "|") {
      if (src[i + 1] === "|") { i++; endCmd(false); }
      else { if (src[i + 1] === "&") i++; endCmd(true); }
    } else if (c === ">") {
      // strip fd number (2>file) from the current word if it is purely digits
      if (inWord && /^\d+$/.test(word)) { word = ""; inWord = false; }
      endWord();
      if (src[i + 1] === ">") i++;
      if (src[i + 1] === "&") { i++; // >&2 duplicates fd, not a file
        while (/\d|-/.test(src[i + 1] ?? "")) i++;
        continue;
      }
      if (src[i + 1] === "|") i++;
      pendingRedirect = true;
    } else if (c === "<") {
      endWord();
      if (src[i + 1] === "<" && src[i + 2] === "<") {
        i += 2; // here-string: next word is data
      } else if (src[i + 1] === "<") {
        // heredoc: read delimiter, then skip the body (it's data, not commands)
        i++;
        if (src[i + 1] === "-") i++;
        while (src[i + 1] === " ") i++;
        const m = /^(['"]?)([A-Za-z0-9_.-]+)\1/.exec(src.slice(i + 1));
        if (m) {
          i += m[0].length;
          const delim = m[2];
          const nl = src.indexOf("\n", i + 1);
          if (nl >= 0) {
            // finish the rest of the current line (e.g. `<<EOF > file`) before skipping the body
            const restOfLine = src.slice(i + 1, nl);
            const lines = src.slice(nl + 1).split("\n");
            let k = 0;
            while (k < lines.length && lines[k].replace(/^\t+/, "") !== delim) k++;
            const after = lines.slice(k + 1).join("\n");
            const head = parseShell(restOfLine);
            for (const hc of head.commands) {
              if (hc.words.length) words.push(...hc.words);
              redirs.push(...hc.redirectsOut);
            }
            substitutions.push(...head.substitutions);
            endCmd(false);
            const tail = parseShell(after);
            commands.push(...tail.commands);
            substitutions.push(...tail.substitutions);
            return { commands, substitutions };
          }
        }
      }
    } else {
      word += c;
      inWord = true;
    }
  }
  endCmd(false);
  return { commands, substitutions };
}

const SHELL_KEYWORDS = new Set(["if", "then", "else", "elif", "do", "while", "until", "!", "coproc", "fi", "done", "esac"]);
const WRAPPERS = new Set(["command", "builtin", "exec", "nohup", "time", "stdbuf", "unbuffer", "caffeinate", "proot-distro"]);
const PRIV = new Set(["su", "sudo", "doas", "pkexec", "tsu", "tsudo"]);
const DEVICE_ADMIN = new Set(["adb", "fastboot", "pm", "cmd", "settings", "am", "setprop", "setenforce", "reboot", "mount", "umount", "insmod", "rmmod", "modprobe", "magisk", "resetprop", "iptables", "ip6tables", "nft", "mkfs", "fdisk", "sfdisk", "parted", "mke2fs", "wipe", "flash_image"]);
const TERMUX_HARDWARE = /^termux-(camera-photo|microphone-record|sms-send|sms-list|sms-inbox|telephony-call|telephony-cellinfo|telephony-deviceinfo|location|contact-list|call-log|clipboard-get|fingerprint|infrared-transmit|usb|wifi-connectioninfo|wifi-scaninfo|nfc|sensor|speech-to-text|keystore|saf-.*)$/;
const SHELLS = new Set(["sh", "bash", "zsh", "dash", "ash", "ksh", "fish", "busybox"]);
const READONLY_TOOLS = new Set(["cat", "less", "more", "head", "tail", "grep", "rg", "ag", "ls", "stat", "wc", "diff", "file", "bat", "tree", "du", "md5sum", "sha256sum", "realpath", "readlink", "echo", "printf", "test", "["]);
const NET_DIRECT = new Set(["curl", "wget", "aria2c", "ssh", "scp", "sftp", "nc", "ncat", "netcat", "socat", "telnet", "ftp", "httpie", "http", "https", "xh"]);
const PKG_MANAGERS: Record<string, { install: Set<string>; exec?: Set<string>; lockfile?: Set<string> }> = {
  npm: { install: new Set(["install", "i", "add", "update", "up", "upgrade", "ci", "publish", "login"]), exec: new Set(["exec", "x"]), lockfile: new Set(["ci"]) },
  pnpm: { install: new Set(["install", "i", "add", "update", "up", "publish"]), exec: new Set(["dlx", "exec"]) },
  yarn: { install: new Set(["install", "add", "upgrade", "up", "publish", "dlx"]), exec: new Set(["dlx"]) },
  bun: { install: new Set(["install", "i", "add", "update", "x"]), exec: new Set(["x"]) },
  pip: { install: new Set(["install", "download"]) },
  pip3: { install: new Set(["install", "download"]) },
  uv: { install: new Set(["add", "sync", "pip", "tool", "run"]) },
  poetry: { install: new Set(["install", "add", "update"]) },
  cargo: { install: new Set(["install", "add", "update", "fetch", "publish"]) },
  go: { install: new Set(["get", "install"]) },
  gem: { install: new Set(["install", "update"]) },
  apt: { install: new Set(["install", "update", "upgrade", "full-upgrade", "dist-upgrade", "remove", "purge", "autoremove"]) },
  "apt-get": { install: new Set(["install", "update", "upgrade", "dist-upgrade", "remove", "purge", "autoremove"]) },
  pkg: { install: new Set(["install", "add", "update", "upgrade", "uninstall", "remove", "reinstall"]) },
  apk: { install: new Set(["add", "del", "update", "upgrade"]) },
  dnf: { install: new Set(["install", "remove", "update", "upgrade"]) },
};
const GIT_NET = new Set(["clone", "fetch", "pull", "ls-remote", "submodule", "remote"]);

function looksLikePath(w: string): boolean {
  if (!w || w.startsWith("-") || w.includes("://") || w.includes("$(...)")) return false;
  return w.includes("/") || w.startsWith(".") || w.startsWith("~") || w.startsWith("$HOME") || w.startsWith("$PREFIX");
}

function stripWrappers(words: string[]): string[] {
  let w = [...words];
  for (let guard = 0; guard < 10 && w.length; guard++) {
    // Shell keywords that precede a real command: `if X`, `then X`, `do X`, `! X` …
    while (w.length && SHELL_KEYWORDS.has(w[0])) w.shift();
    while (w.length && /^[A-Za-z_][A-Za-z0-9_]*=/.test(w[0])) w.shift(); // VAR=val cmd
    const b = P.basename(w[0] ?? "");
    if (b === "env") {
      w.shift();
      while (w.length && (w[0].startsWith("-") || /^[A-Za-z_][A-Za-z0-9_]*=/.test(w[0]))) w.shift();
    } else if (WRAPPERS.has(b)) {
      w.shift();
      while (w.length && w[0].startsWith("-")) w.shift();
    } else if (b === "nice" || b === "ionice" || b === "timeout" || b === "chrt" || b === "taskset") {
      w.shift();
      while (w.length && (w[0].startsWith("-") || /^[\d.]+[smhd]?$/.test(w[0]) || /^0x[0-9a-f]+$/i.test(w[0]))) {
        const flag = w.shift()!;
        if ((flag === "-n" || flag === "-c" || flag === "-s" || flag === "-k") && w.length) w.shift();
      }
    } else if (b === "xargs") {
      w.shift();
      while (w.length && w[0].startsWith("-")) {
        const flag = w.shift()!;
        if (/^-[ILPsnd]$/.test(flag) && w.length) w.shift();
      }
    } else break;
  }
  return w;
}

function analyzeSimple(cmd: SimpleCommand, ctx: PolicyContext, depth: number, inPipeline: SimpleCommand[]): Finding[] {
  const out: Finding[] = [];
  for (const r of cmd.redirectsOut) {
    if (r === "/dev/null" || r === "/dev/stdout" || r === "/dev/stderr") continue;
    out.push(writeFinding(resolvePath(r, ctx), ctx, true));
  }
  const w = stripWrappers(cmd.words);
  if (!w.length) return out;
  const argv0 = P.basename(w[0]);
  const args = w.slice(1);
  const sub = args.find((a) => !a.startsWith("-")) ?? "";

  if (PRIV.has(argv0)) out.push({ tier: 3, reason: `${argv0}: root/privilege escalation is not available to the agent` });
  if (DEVICE_ADMIN.has(argv0) || /^mkfs\./.test(argv0))
    out.push({ tier: 3, reason: `${argv0}: device/system administration is off-limits (use the device tools)` });
  if (TERMUX_HARDWARE.test(argv0))
    out.push({ tier: 3, reason: `${argv0}: hardware access only through the device tools, which ask you natively` });
  if (argv0 === "termux-reload-settings" || argv0 === "termux-setup-storage" || argv0 === "termux-change-repo")
    out.push({ tier: 3, reason: `${argv0} changes Termux configuration` });

  // Nested shells / eval: analyse the inner script.
  if ((SHELLS.has(argv0) && args.includes("-c")) || argv0 === "eval") {
    const inner = argv0 === "eval" ? args.join(" ") : args[args.indexOf("-c") + 1] ?? "";
    if (depth < 4) {
      out.push(...analyzeExec(inner, ctx, depth + 1));
      // Conservative: also treat every argument as its own script, so quoting tricks can't hide a command.
      for (const a of args) if (a.includes(" ") && a !== inner) out.push(...analyzeExec(a, ctx, depth + 1));
    } else out.push({ tier: 2, reason: "deeply nested shell" });
  }

  // Pipe-to-interpreter of downloaded content: `curl … | sh`
  if (cmd.pipedInto && (SHELLS.has(argv0) || /^(python3?|node|perl|ruby|php)$/.test(argv0)) && !args.some((a) => !a.startsWith("-"))) {
    if (inPipeline.some((c) => NET_DIRECT.has(P.basename(stripWrappers(c.words)[0] ?? ""))))
      out.push({ tier: 2, reason: "runs code downloaded from the network (pipe to interpreter)" });
  }

  // Network
  if (NET_DIRECT.has(argv0)) {
    const target = args.find((a) => /:\/\/|@|^[\w.-]+\.[a-z]{2,}/i.test(a)) ?? args.join(" ");
    out.push({ tier: 1, reason: `network access: ${argv0} ${target}`.trim(), grant: "network" });
  }
  if (argv0 === "git") {
    const gsub = args.filter((a) => !a.startsWith("-"))[0] ?? "";
    if (gsub === "push") {
      if (args.some((a) => a === "-f" || a === "--force" || a.startsWith("--force-with-lease") || a.startsWith("+") || a === "--mirror" || a === "--delete" || a === "-d"))
        out.push({ tier: 2, reason: "git push that rewrites or deletes remote history" });
      else out.push({ tier: 1, reason: "git push (publishes your code)", grant: "git-push" });
    } else if (GIT_NET.has(gsub)) out.push({ tier: 1, reason: `network access: git ${gsub}`, grant: "network" });
    if (gsub === "clean" && args.some((a) => /^-\w*x/i.test(a))) out.push({ tier: 2, reason: "git clean -x deletes ignored files, which snapshots do not cover" });
    if (gsub === "config" && args.includes("--global")) out.push({ tier: 2, reason: "changes global git config" });
    // History that neither git's reflog nor DevEnv's snapshots (which skip .git) can bring back.
    const gargs = args.filter((a) => !a.startsWith("-"));
    const gone = (gsub === "reflog" && (gargs[1] === "expire" || gargs[1] === "delete"))
      || (gsub === "gc" && args.some((a) => a === "--prune=now" || a === "--prune=all"))
      || gsub === "prune"
      || (gsub === "stash" && (gargs[1] === "drop" || gargs[1] === "clear"))
      || (gsub === "update-ref" && args.includes("-d"));
    if (gone) out.push({ tier: 2, reason: `git ${gargs.slice(0, 2).join(" ")} permanently deletes git history (undo can't bring it back)` });
  }
  const pm = PKG_MANAGERS[argv0];
  if (pm) {
    const pkgs = args.filter((a) => !a.startsWith("-")).slice(1);
    if (pm.exec?.has(sub)) out.push({ tier: ctx.trusted ? 1 : 2, reason: `${argv0} ${sub} downloads and runs a package`, grant: "run-remote-packages" });
    else if (pm.install.has(sub)) {
      const lockfileOnly = (pm.lockfile?.has(sub) ?? false) || ((argv0 === "npm" || argv0 === "pnpm" || argv0 === "yarn" || argv0 === "bun") && (sub === "install" || sub === "i") && pkgs.length === 0);
      const reqFile = (argv0 === "pip" || argv0 === "pip3") && args.includes("-r");
      if ((lockfileOnly || reqFile) && ctx.trusted) out.push(t0("install pinned project dependencies"));
      else if (lockfileOnly || reqFile)
        out.push({ tier: 1, reason: `install project dependencies in an untrusted workspace (lifecycle scripts can run code${argv0 === "npm" ? "; consider --ignore-scripts" : ""})`, grant: "packages" });
      else out.push({ tier: 1, reason: `install packages: ${argv0} ${sub} ${pkgs.join(" ")}`.trim(), grant: "packages" });
    }
  }
  if (argv0 === "npx" || argv0 === "bunx" || argv0 === "pipx" || argv0 === "uvx")
    out.push({ tier: ctx.trusted ? 1 : 2, reason: `${argv0} downloads and runs a package`, grant: "run-remote-packages" });

  // Network exposure: a server on 0.0.0.0 / :: is reachable by anyone on the same Wi-Fi.
  const exposes = args.some((a, i) =>
    /^(--?(host|bind|listen|address|addr|ip|H|h|b)=)?(0\.0\.0\.0|::|\[::\])(:\d+)?$/.test(a) &&
    (/=/.test(a) || /^--?(host|bind|listen|address|addr|ip|H|h|b)$/.test(args[i - 1] ?? "") || /^(0\.0\.0\.0|\[::\])(:\d+)$/.test(a)));
  if (exposes) out.push({ tier: 1, reason: "server listens on all network interfaces (reachable from the Wi-Fi network); prefer 127.0.0.1", grant: "expose-network" });

  // Process control
  if (argv0 === "kill" || argv0 === "pkill" || argv0 === "killall")
    out.push({ tier: 1, reason: `${argv0}: stop processes`, grant: "process-control" });
  if (argv0 === "crontab" || argv0 === "termux-job-scheduler" || argv0 === "at")
    out.push({ tier: 2, reason: `${argv0}: schedules code to run later` });

  // Paths mentioned as arguments
  const destructive = new Set(["rm", "rmdir", "shred", "unlink", "truncate"]);
  // For these every operand is a file, so a bare name (`rm -rf src`) is checked too: after a `cd`
  // it can point anywhere.
  const bareIsPath = destructive.has(argv0) || FILE_OPERANDS.has(argv0);
  const pathArgs = args.filter((a) => looksLikePath(a) || (bareIsPath && !!a && !a.startsWith("-") && !a.includes("://"))).map((a) => resolvePath(a, ctx));
  const writers = new Set(["cp", "mv", "tee", "ln", "install", "touch", "mkdir", "chmod", "chown", "chgrp", "dd", "rsync", "sed", "perl", "patch", "tar", "unzip", "git", ...destructive]);
  const recursive = args.some((a) => /^-\w*[rR]/.test(a) || a === "--recursive");
  for (const p of pathArgs) {
    if (isSecret(p, ctx)) { out.push({ tier: 3, reason: `touches secrets (${p})` }); continue; }
    const isReader = READONLY_TOOLS.has(argv0) || (argv0 === "sed" && !args.some((a) => /^-\w*i/.test(a)));
    if (isProtected(p, ctx) && !isReader && writers.has(argv0)) {
      out.push({ tier: 3, reason: `${argv0} on protected path (${p})` });
      continue;
    }
    if (destructive.has(argv0) || (argv0 === "find" && args.includes("-delete"))) {
      // Snapshots skip .git: deleting it (or inside it) loses commits for good.
      if (inWorkspace(p, ctx) && argv0 !== "find" && /(^|\/)\.git(\/|$)/.test(p.slice(ctx.workspace.length))) {
        out.push({ tier: 2, reason: `${argv0} on the project's git history (${p}); undo can't bring it back` });
        continue;
      }
      if (inWorkspace(p, ctx) && (p !== ctx.workspace || argv0 === "find")) continue; // snapshot covers it
      if (within(p, "/tmp") || within(p, `${ctx.prefix}/tmp`)) continue;
      if (p === ctx.workspace) out.push({ tier: 2, reason: `${argv0} on the whole workspace (${p})` });
      else if (isProtected(p, ctx) || p === "/" || p === ctx.home) out.push({ tier: 3, reason: `${argv0} on ${p} would break the environment` });
      else if (within(p, UNKNOWN_CWD)) out.push({ tier: 2, reason: `${argv0} after a cd DevEnv can't follow (${p.slice(UNKNOWN_CWD.length + 1) || "."})` });
      else out.push({ tier: 2, reason: `${argv0} outside the workspace (${p})` });
    } else if ((argv0 === "chmod" || argv0 === "chown") && recursive && !inWorkspace(p, ctx)) {
      out.push({ tier: 2, reason: `recursive ${argv0} outside the workspace (${p})` });
    }
  }
  // dd to devices
  for (const a of args) if (argv0 === "dd" && /^of=\/dev\//.test(a)) out.push({ tier: 3, reason: "dd to a device" });

  return out;
}

const FILE_OPERANDS = new Set(["cp", "mv", "tee", "ln", "install", "touch", "mkdir", "chmod", "chown", "chgrp"]);
/** Where relative paths start after a `cd` we can't follow (`cd "$X"`, `cd -`, `popd`): nowhere. */
const UNKNOWN_CWD = "/nonexistent-devenv-cwd";

/** The directory a `cd`/`pushd`/`popd` moves to, or undefined if `w` isn't one. */
function cdTarget(w: string[], cur: PolicyContext): string | undefined {
  const argv0 = P.basename(w[0] ?? "");
  if (argv0 === "popd") return UNKNOWN_CWD;
  if (argv0 !== "cd" && argv0 !== "pushd" && argv0 !== "chdir") return undefined;
  const dir = w.slice(1).find((a) => !/^-[LPe@]+$/.test(a));
  if (dir === undefined) return argv0 === "pushd" ? UNKNOWN_CWD : cur.home;
  if (dir === "-" || /[$`*?[]/.test(dir.replace(/^\$HOME(?=\/|$)|^\$\{HOME\}(?=\/|$)/, ""))) return UNKNOWN_CWD;
  return resolvePath(dir, cur);
}

function analyzeExec(command: string, ctx: PolicyContext, depth = 0): Finding[] {
  const { commands, substitutions } = parseShell(command);
  const out: Finding[] = [];
  // group into pipelines for curl|sh detection
  let pipeline: SimpleCommand[] = [];
  // Follow `cd`: `cd ~ && rm -rf .config` must be checked as ~/.config, not as a workspace path.
  // (A subshell's `cd` is followed too: stricter than the shell, never looser.)
  let cur = ctx;
  for (const c of commands) {
    if (!c.pipedInto) pipeline = [];
    pipeline.push(c);
    out.push(...analyzeSimple(c, cur, depth, pipeline));
    const to = cdTarget(stripWrappers(c.words), cur);
    if (to !== undefined) cur = { ...cur, cwd: to };
  }
  for (const s of substitutions) if (depth < 4) out.push(...analyzeExec(s, ctx, depth + 1));
  return out;
}

// ---------------------------------------------------------------------------------------------
// Device capabilities (served by the broker; each tier-2 one is confirmed with a native dialog)
// ---------------------------------------------------------------------------------------------

export const DEVICE_CAPS: Record<string, Finding> = {
  notify: t0("post a notification"),
  vibrate: t0("vibrate"),
  toast: t0("show a toast"),
  battery: t0("read battery status"),
  tts: t0("speak text"),
  clipboard_set: t0("set clipboard"),
  model_status: t0("model status"),
  open_url: { tier: 1, reason: "open a URL in the browser", grant: "open-url" },
  share: { tier: 2, reason: "share content to another app" },
  clipboard_get: { tier: 2, reason: "read clipboard (may contain passwords)" },
  camera_photo: { tier: 2, reason: "take a photo" },
  mic_record: { tier: 2, reason: "record audio" },
  location: { tier: 2, reason: "read location" },
  sms_send: { tier: 2, reason: "send an SMS" },
  contacts: { tier: 2, reason: "read contacts" },
  pkg_install: { tier: 2, reason: "install a Termux package (outside the sandbox)" },
  // App development loop. Android's own installer screen is the confirmation for installs.
  build_apk: t0("build the workspace's Android app with the DevEnv toolchain"),
  apk_install: t0("install an app built in the workspace (Android asks before a first install)"),
  new_app: t0("start a new app from a template inside the workspace"),
  home_shortcut: { tier: 2, reason: "add a home-screen icon" },
  launch_app: { tier: 1, reason: "launch an app you built here", grant: "launch-app" },
  app_intent: { tier: 1, reason: "send intents to apps you built here (open screens, broadcasts, services)", grant: "launch-app" },
  app_logs: t0("read the logs of apps you built here"),
  // Replacing default apps: the agent only OPENS the Settings page; the user makes the change.
  open_settings: t0("open a Settings page (you make any change yourself)"),
  list_apps: { tier: 1, reason: "list installed apps (to find one to replace)", grant: "list-apps" },
  info: t0("read this phone's hardware profile"),
  // Hardware. Reading motion/environment sensors and controlling outputs (light, speaker,
  // brightness) are low risk; anything that reveals location, identity or listens asks.
  sensors: { tier: 1, reason: "read the phone's sensors", grant: "sensors" },
  torch: t0("turn the flashlight on/off"),
  media_player: t0("play audio on the speaker"),
  volume: t0("read or set the volume"),
  speech_to_text: { tier: 2, reason: "listen with the microphone (speech to text)" },
  camera_info: t0("list the cameras"),
  audio_info: t0("read audio hardware info"),
  wifi: { tier: 2, reason: "read Wi-Fi info (reveals location)" },
  telephony: { tier: 2, reason: "read mobile network / SIM info" },
  infrared: { tier: 1, reason: "use the infrared blaster", grant: "infrared" },
  nfc: { tier: 1, reason: "read an NFC tag", grant: "nfc" },
  fingerprint: t0("ask you to confirm with your fingerprint"),
  usb: { tier: 1, reason: "list USB devices", grant: "usb" },
  brightness: t0("set screen brightness"),
  vibrate_pattern: t0("vibrate"),
  // Using other apps (Accessibility). One approval per agent session covers all phone_* tools;
  // the DevEnv app refuses only DevEnv and Termux (where approvals happen).
  phone_screen: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
  phone_screenshot: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
  phone_tap: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
  phone_type: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
  phone_scroll: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
  phone_swipe: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
  phone_key: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
  phone_open_app: { tier: 1, reason: "use your apps (read the screen, tap, type)", grant: "phone" },
};

// ---------------------------------------------------------------------------------------------
// Evaluate
// ---------------------------------------------------------------------------------------------

function findingsFor(action: Action, ctx: PolicyContext): Finding[] {
  switch (action.kind) {
    case "read":
    case "list":
      return [readFinding(resolvePath(action.path, ctx), ctx)];
    case "write":
      return [writeFinding(resolvePath(action.path, ctx), ctx)];
    case "exec":
      return analyzeExec(action.command, ctx);
    case "network":
      return [{ tier: 1, reason: `network access: ${action.target}`, grant: action.grant ?? "network" }];
    case "device":
      return [DEVICE_CAPS[action.capability] ?? { tier: 3, reason: `unknown device capability ${action.capability}` }];
    case "other":
      return [{ tier: action.tier, reason: action.reason }];
  }
}

export function evaluate(action: Action | Action[], ctx: PolicyContext): Decision {
  const actions = Array.isArray(action) ? action : [action];
  const findings = actions.flatMap((a) => findingsFor(a, ctx)).filter((f) => f.tier > 0);
  if (!findings.length) return { decision: "allow", tier: 0, reason: "ok", grantKeys: [] };

  const raw = Math.max(...findings.map((f) => f.tier)) as Tier;
  const escalated = raw === 1 && !ctx.trusted;
  const tier: Tier = escalated ? 2 : raw;
  let reason = [...new Set(findings.filter((f) => f.tier === raw).map((f) => f.reason))].join("; ");
  if (escalated) reason += " (untrusted workspace: asks every time)";
  const grantKeys = tier === 1 ? [...new Set(findings.filter((f) => f.grant).map((f) => f.grant!))] : [];

  if (tier === 3) return { decision: "deny", tier, reason, grantKeys: [] };
  if (tier === 1 && ctx.trusted && ctx.autoApproveTier1)
    return { decision: "allow", tier, reason: `${reason} (auto-approved: trusted workspace)`, grantKeys };
  if (tier === 1 && grantKeys.length && grantKeys.every((g) => ctx.grants?.has(g)))
    return { decision: "allow", tier, reason: `${reason} (approved for this session)`, grantKeys };
  if (!ctx.interactive) return { decision: "deny", tier, reason: `${reason} — needs your approval, but no one can answer prompts in this mode`, grantKeys };
  return { decision: "ask", tier, reason, grantKeys };
}

// ---------------------------------------------------------------------------------------------
// Adapters: agent tool calls -> Actions
// ---------------------------------------------------------------------------------------------

type Input = Record<string, unknown>;
const str = (v: unknown): string | undefined => (typeof v === "string" && v.length ? v : undefined);

/** pi built-in tools: read, write, edit, bash, grep, find, ls (+ devenv device tools). */
export function piToActions(toolName: string, input: Input, ctx: PolicyContext): Action[] {
  const p = str(input.path) ?? str(input.file_path) ?? str(input.directory) ?? str(input.dir);
  switch (toolName) {
    case "read":
      return [{ kind: "read", path: p ?? ctx.cwd }];
    case "write":
    case "edit":
      return [{ kind: "write", path: p ?? "" }];
    case "ls":
    case "grep":
    case "find":
      return [{ kind: "list", path: p ?? ctx.cwd }];
    case "bash":
      return [{ kind: "exec", command: str(input.command) ?? "" }];
    default:
      // Device tools are gated by the broker itself (native Android dialog, or Claude Code's own
      // prompt when Remote Control is on: see claudeDeviceDecision in broker/device.ts).
      if (toolName.startsWith("device_") || toolName.startsWith("devenv_")) return [];
      return [{ kind: "other", name: toolName, tier: 2, reason: `unrecognised tool ${toolName}` }];
  }
}

/** Claude Code tools (PreToolUse hook payload). */
export function claudeToActions(toolName: string, input: Input, ctx: PolicyContext): Action[] {
  const p = str(input.file_path) ?? str(input.notebook_path) ?? str(input.path);
  switch (toolName) {
    case "Read":
      return [{ kind: "read", path: p ?? ctx.cwd }];
    case "Write":
    case "Edit":
    case "MultiEdit":
    case "NotebookEdit":
      return [{ kind: "write", path: p ?? "" }];
    case "Glob":
    case "Grep":
    case "LS":
      return [{ kind: "list", path: p ?? ctx.cwd }];
    case "Bash":
    case "Monitor": // runs a shell command and streams its output: same rules as Bash
      return [{ kind: "exec", command: str(input.command) ?? "" }];
    case "BashOutput":
    case "TaskOutput":
      return [];
    case "WebFetch":
      return [{ kind: "network", target: str(input.url) ?? "web", grant: "web" }];
    case "WebSearch":
      return [{ kind: "network", target: `search: ${str(input.query) ?? ""}`, grant: "web" }];
    case "Task":
    case "Agent":
    case "TodoWrite":
    case "TodoRead":
    case "KillShell":
    case "KillBash":
    case "ExitPlanMode":
    case "AskUserQuestion":
    case "Skill":
    case "SlashCommand":
    case "ToolSearch":
    // Claude Code's own bookkeeping: waiting, task lists, plans, reminders, notifications to the
    // user, reading MCP resources. No files, commands or network of their own.
    case "Yield":
    case "TaskStop":
    case "TaskCreate":
    case "TaskUpdate":
    case "TaskList":
    case "TaskGet":
    case "EnterPlanMode":
    case "CronCreate":
    case "CronDelete":
    case "CronList":
    case "ScheduleWakeup":
    case "PushNotification":
    case "SendMessage":
    case "ListMcpResourcesTool":
    case "ReadMcpResourceTool":
      return [];
    default:
      // Device tools are gated by the broker itself (native Android confirmation dialog).
      if (toolName.startsWith("mcp__devenv__")) return [];
      if (toolName.startsWith("mcp__")) return [{ kind: "other", name: toolName, tier: 1, reason: `external MCP tool ${toolName}` }];
      return [{ kind: "other", name: toolName, tier: 2, reason: `unrecognised tool ${toolName}` }];
  }
}

/** Files an OpenCode apply_patch touches ("*** Add/Update/Delete File: p", "*** Move to: p"). */
export function patchPaths(patch: string): string[] {
  const out: string[] = [];
  for (const m of patch.matchAll(/^\*\*\* (?:Add File|Update File|Delete File|Move to): (.+)$/gm)) out.push(m[1].trim());
  return out;
}

/** OpenCode tools (DevEnv's OpenCode plugin, tool.execute.before). */
export function opencodeToActions(toolName: string, input: Input, ctx: PolicyContext): Action[] {
  const p = str(input.filePath) ?? str(input.path);
  switch (toolName) {
    case "read":
    case "lsp":
      return [{ kind: "read", path: p ?? ctx.cwd }];
    case "write":
    case "edit":
      return [{ kind: "write", path: p ?? "" }];
    case "apply_patch": {
      const paths = patchPaths(str(input.patchText) ?? "");
      // A patch that names no file can't be checked: ask.
      return paths.length ? paths.map((path) => ({ kind: "write" as const, path }))
        : [{ kind: "other", name: toolName, tier: 2, reason: "a patch that names no files" }];
    }
    case "glob":
    case "grep":
    case "list":
      return [{ kind: "list", path: p ?? ctx.cwd }];
    case "bash":
      return [{ kind: "exec", command: str(input.command) ?? "" }];
    case "webfetch":
      return [{ kind: "network", target: str(input.url) ?? "web", grant: "web" }];
    case "websearch":
    case "codesearch":
      return [{ kind: "network", target: `search: ${str(input.query) ?? ""}`, grant: "web" }];
    // OpenCode's own bookkeeping: subagents (their tools are checked too), to-dos, questions,
    // plan mode, skills (reads SKILL.md files), invalid-call notices.
    case "task":
    case "todowrite":
    case "todoread":
    case "question":
    case "plan_enter":
    case "plan_exit":
    case "skill":
    case "invalid":
      return [];
    default:
      // DevEnv's own MCP server (device tools): gated by the broker (native Android dialog).
      if (toolName.startsWith("devenv_")) return [];
      return [{ kind: "other", name: toolName, tier: 2, reason: `unrecognised tool ${toolName}` }];
  }
}
