// Runs the shared Eigen test vectors with plain Node (no test framework).
// Usage: node tests/vectors_test.js [path-to-vectors.txt]
// Default path "../../tests/vectors.txt" is relative to the clients/javascript cwd.

"use strict";

const fs = require("fs");
const path = require("path");
const eigen = require(path.join(__dirname, "..", "eigen"));

const vectorsPath = process.argv[2] || "../../tests/vectors.txt";

let content;
try {
  content = fs.readFileSync(vectorsPath, "utf8");
} catch (err) {
  process.stderr.write("error: cannot open vectors file '" + vectorsPath + "': " + err.message + "\n");
  process.exit(1);
}

// Tokenize: skip comment lines (first non-space char '#'), split on whitespace.
const tokens = [];
for (const rawLine of content.split("\n")) {
  const stripped = rawLine.replace(/\r$/, "");
  if (/^\s*#/.test(stripped)) continue;
  for (const tok of stripped.split(/\s+/)) {
    if (tok !== "") tokens.push(tok);
  }
}

let pos = 0;
function peek() { return pos < tokens.length ? tokens[pos] : undefined; }
function nextTok() { const t = tokens[pos]; pos++; return t; }

function readMatrix() {
  const rows = Number(nextTok());
  const cols = Number(nextTok());
  if (!Number.isInteger(rows) || !Number.isInteger(cols) || rows < 0 || cols < 0) {
    throw new Error("malformed matrix dimensions in vectors file");
  }
  const m = [];
  for (let i = 0; i < rows; i++) {
    const row = [];
    for (let j = 0; j < cols; j++) {
      const v = Number(nextTok());
      if (nextTok === undefined || Number.isNaN(v)) {
        throw new Error("malformed matrix entry in vectors file");
      }
      row.push(v);
    }
    m.push(row);
  }
  return m;
}

function matricesClose(got, expected, tol) {
  if (!Array.isArray(got) || got.length !== expected.length) return false;
  for (let i = 0; i < expected.length; i++) {
    if (!Array.isArray(got[i]) || got[i].length !== expected[i].length) return false;
    for (let j = 0; j < expected[i].length; j++) {
      const v = got[i][j];
      // NaN/inf must fail: NaN comparisons are false, so check explicitly.
      if (typeof v !== "number" || !Number.isFinite(v)) return false;
      if (Math.abs(v - expected[i][j]) > tol) return false;
    }
  }
  return true;
}

let passed = 0;
let failed = 0;

try {
  while (peek() !== undefined) {
    const kw = nextTok();
    if (kw !== "case") {
      process.stderr.write("error: expected 'case', got '" + kw + "'\n");
      process.exit(1);
    }
    const name = nextTok();
    const op = nextTok();
    const status = nextTok();
    let tol = 1e-9;
    let scalar = null;
    while (peek() !== undefined && /^[\w_]+=/.test(peek())) {
      const kv = nextTok();
      const eq = kv.indexOf("=");
      const k = kv.slice(0, eq);
      const v = kv.slice(eq + 1);
      if (k === "tol") tol = Number(v);
      else if (k === "scalar") scalar = Number(v);
    }

    if (nextTok() !== "a") throw new Error("expected 'a' in case " + name);
    const a = readMatrix();
    let b = null;
    if (peek() === "b") { nextTok(); b = readMatrix(); }
    let expected = null;
    if (peek() === "expect") { nextTok(); expected = readMatrix(); }
    if (peek() === "end") nextTok();

    function compute() {
      if (op === "add") return eigen.add(a, b);
      else if (op === "sub") return eigen.sub(a, b);
      else if (op === "mul") return eigen.mul(a, b);
      else if (op === "scale") return eigen.scale(a, scalar);
      else if (op === "transpose") return eigen.transpose(a);
      else if (op === "det") return [[eigen.det(a)]];
      else if (op === "inverse") return eigen.inverse(a);
      else throw new Error("unknown op '" + op + "'");
    }

    let result = null;
    let okCall = true;
    try {
      result = compute();
    } catch (e) {
      okCall = false;
    }

    let caseOk;
    if (status === "error") caseOk = !okCall;
    else if (status === "ok") caseOk = okCall && matricesClose(result, expected, tol);
    else caseOk = false;

    if (caseOk) {
      console.log("ok " + name);
      passed++;
    } else {
      console.log("FAIL " + name);
      failed++;
    }
  }
} catch (err) {
  process.stderr.write("error: " + err.message + "\n");
  process.exit(1);
}

console.log(passed + " passed, " + failed + " failed, " + (passed + failed) + " total");
process.exit(failed > 0 ? 1 : 0);
