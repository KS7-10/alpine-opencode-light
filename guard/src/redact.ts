// Redact secret-looking strings from tool output before it reaches the model, the session
// log, or (in Claude mode) the cloud. Best effort: false negatives are possible, so the
// primary control is still "secrets are not readable" (policy.ts).

const RULES: Array<[RegExp, string]> = [
  [/-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/g, "[REDACTED PRIVATE KEY]"],
  [/\bsk-ant-[A-Za-z0-9_-]{20,}/g, "[REDACTED anthropic key]"],
  [/\bsk-(proj-)?[A-Za-z0-9_-]{20,}/g, "[REDACTED api key]"],
  [/\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}/g, "[REDACTED github token]"],
  [/\bgithub_pat_[A-Za-z0-9_]{40,}/g, "[REDACTED github token]"],
  [/\bglpat-[A-Za-z0-9_-]{20,}/g, "[REDACTED gitlab token]"],
  [/\bxox[abposr]-[A-Za-z0-9-]{10,}/g, "[REDACTED slack token]"],
  [/\bAKIA[0-9A-Z]{16}\b/g, "[REDACTED aws key id]"],
  [/\bAIza[0-9A-Za-z_-]{35}\b/g, "[REDACTED google api key]"],
  [/\bhf_[A-Za-z0-9]{30,}\b/g, "[REDACTED hf token]"],
  [/\bnpm_[A-Za-z0-9]{36}\b/g, "[REDACTED npm token]"],
  [/\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/g, "[REDACTED jwt]"],
  // KEY=value / key: "value" — only literal, secret-looking values (not code like os.environ["X"]).
  [/(\b(?:password|passwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token|client[_-]?secret)\b\s*[:=]\s*)(["']?)(?=[A-Za-z0-9_\-+/=.!@#$%^&*~]{8,}\2(?:\s|$|[,;}]))(?=[^\s"']*\d)[A-Za-z0-9_\-+/=.!@#$%^&*~]{8,}\2/gim, "$1$2[REDACTED]$2"],
  [/(\b[a-z][a-z0-9+.-]*:\/\/[^:\s/@]+:)[^@\s]{3,}(@)/gi, "$1[REDACTED]$2"],
];

export function redact(text: string): { text: string; count: number } {
  let count = 0;
  let out = text;
  for (const [re, rep] of RULES) {
    out = out.replace(re, (...m) => {
      count++;
      return rep.replace(/\$(\d)/g, (_, n) => (m[Number(n)] as string) ?? "");
    });
  }
  return { text: out, count };
}
