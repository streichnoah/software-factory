#!/usr/bin/env node
// Coverage of the lines this branch adds or changes ("new code"), the
// number SonarQube's quality gate checks on a pull request (>= 80 %).
//
// Usage (in the project root, after `pnpm test:coverage`):
//   node new-code-coverage.mjs [--base <ref>] [--lcov <file>] [--min <percent>]
//
// New code = lines added or changed since the merge base with origin/main,
// committed or not, plus untracked files. Coverage counts lines and branches
// like SonarQube: (covered lines + covered branches) / (lines + branches).
// Files SonarQube does not measure are skipped (tests, configs, layout.tsx,
// coverage/, public/; keep in sync with ci-node.yml). A changed source file
// missing from the coverage report counts its changed code lines as
// uncovered, as in SonarQube (mygarage #20: a component no test loaded made
// the gate fail with 51.5 %). Lines SonarQube does not see as executable
// (pure markup) may still be counted here, so the result errs on the low side.
// Exit code 1 when coverage is below --min (default 85, a margin over 80).

import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";

const args = process.argv.slice(2);
const opt = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};
const git = (...a) => execFileSync("git", a, { encoding: "utf8", maxBuffer: 64 << 20 });

const root = git("rev-parse", "--show-toplevel").trim();
process.chdir(root);
const lcovFile = opt("lcov", "coverage/lcov.info");
const min = Number(opt("min", "85"));
let base = opt("base", "");
if (!base) {
  try {
    base = git("merge-base", "origin/main", "HEAD").trim();
  } catch {
    console.error("No merge base with origin/main (run `git fetch origin main`), or pass --base.");
    process.exit(2);
  }
}

const SOURCE = /\.(ts|tsx|js|jsx|mjs|cjs|mts|cts)$/;
const SKIP = [
  /\.(test|spec)\.(ts|tsx|js|jsx)$/,
  /(^|\/)coverage\//,
  /(^|\/)public\//,
  /\.config\.(ts|mjs|js|cjs|mts)$/,
  /(^|\/)layout\.tsx$/,
  /(^|\/)node_modules\//,
  /\.d\.ts$/,
];
const measured = (f) => SOURCE.test(f) && !SKIP.some((re) => re.test(f));

// Changed lines per file (new side of the diff, working tree included).
const changed = new Map();
let file = null;
for (const line of git("diff", "-U0", "--no-color", "--no-renames", base, "--").split("\n")) {
  if (line.startsWith("+++ ")) {
    file = line === "+++ /dev/null" ? null : line.slice(6);
    if (file && measured(file) && !changed.has(file)) changed.set(file, new Set());
    continue;
  }
  const hunk = line.match(/^@@ -\S+ \+(\d+)(?:,(\d+))? @@/);
  if (hunk && file && changed.has(file)) {
    const start = Number(hunk[1]);
    const count = hunk[2] === undefined ? 1 : Number(hunk[2]);
    for (let n = start; n < start + count; n++) changed.get(file).add(n);
  }
}
for (const f of git("ls-files", "--others", "--exclude-standard").split("\n").filter(Boolean)) {
  if (!measured(f)) continue;
  const lines = readFileSync(f, "utf8").split("\n").length;
  changed.set(f, new Set(Array.from({ length: lines }, (_, i) => i + 1)));
}

if (changed.size === 0) {
  console.log("No measured source files changed: nothing to cover.");
  process.exit(0);
}
if (!existsSync(lcovFile)) {
  console.error(`${lcovFile} not found: run \`pnpm test:coverage\` first.`);
  process.exit(2);
}

// lcov: SF:<path>, DA:<line>,<hits>, BRDA:<line>,<block>,<branch>,<taken|->
const report = new Map();
let cur = null;
for (const line of readFileSync(lcovFile, "utf8").split("\n")) {
  if (line.startsWith("SF:")) {
    const p = line.slice(3).trim();
    const rel = path.isAbsolute(p) ? path.relative(root, p) : path.normalize(p);
    cur = { lines: new Map(), branches: [] };
    report.set(rel.split(path.sep).join("/"), cur);
  } else if (cur && line.startsWith("DA:")) {
    const [n, hits] = line.slice(3).split(",");
    cur.lines.set(Number(n), Number(hits) > 0);
  } else if (cur && line.startsWith("BRDA:")) {
    const [n, , , taken] = line.slice(5).split(",");
    cur.branches.push({ line: Number(n), covered: taken !== "-" && Number(taken) > 0 });
  }
}

const ranges = (nums) => {
  const out = [];
  for (const n of [...nums].sort((a, b) => a - b)) {
    const last = out[out.length - 1];
    if (last && n === last[1] + 1) last[1] = n;
    else out.push([n, n]);
  }
  return out.map(([a, b]) => (a === b ? `${a}` : `${a}-${b}`)).join(",");
};

let total = 0;
let covered = 0;
const rows = [];
for (const [f, lines] of changed) {
  const data = report.get(f);
  if (!data) {
    // Not loaded by any test: SonarQube counts its code as uncovered.
    const text = existsSync(f) ? readFileSync(f, "utf8").split("\n") : [];
    const code = [...lines].filter((n) => {
      const t = (text[n - 1] ?? "").trim();
      return t && !/^(\/\/|\/\*|\*|import\s|export\s+(type|interface)\s|[)}\]>;,]+$|<\/)/.test(t);
    });
    if (code.length === 0) continue;
    total += code.length;
    rows.push({ f, toCover: code.length, missed: code.length, uncovered: code, unloaded: true });
    continue;
  }
  let fileTotal = 0;
  let fileCovered = 0;
  const uncovered = new Set();
  for (const n of lines) {
    if (!data.lines.has(n)) continue;
    fileTotal++;
    if (data.lines.get(n)) fileCovered++;
    else uncovered.add(n);
  }
  for (const b of data.branches) {
    if (!lines.has(b.line)) continue;
    fileTotal++;
    if (b.covered) fileCovered++;
    else uncovered.add(b.line);
  }
  if (fileTotal === 0) continue;
  total += fileTotal;
  covered += fileCovered;
  if (fileCovered < fileTotal) {
    rows.push({ f, toCover: fileTotal, missed: fileTotal - fileCovered, uncovered: [...uncovered] });
  }
}

const pct = total === 0 ? 100 : (100 * covered) / total;
console.log(`Coverage on new code: ${pct.toFixed(1)} % (${covered}/${total} lines and branches, required ${min} %)`);
if (rows.length) {
  console.log("\nNot covered (file: missed/to cover, changed lines without coverage):");
  for (const r of rows.sort((a, b) => b.missed - a.missed)) {
    const why = r.unloaded ? " (no test loads this file)" : "";
    console.log(`- ${r.f}: ${r.missed}/${r.toCover}, lines ${ranges(r.uncovered)}${why}`);
  }
}
process.exit(pct + 1e-9 >= min ? 0 : 1);
