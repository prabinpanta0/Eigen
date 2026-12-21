// CLI: node main.js <op> <a> [b]   |   node main.js scale <scalar> <a>
// ops: add sub mul transpose det inverse; scale takes a scalar first.
// Matrices use the literal format "1,2;3,4" (rows ';', entries ',').

"use strict";

const path = require("path");
const eigen = require(path.join(__dirname, "eigen"));

function usage() {
  process.stderr.write("usage: node main.js <op> <a> [b]\n");
  process.stderr.write("       node main.js scale <scalar> <a>\n");
  process.stderr.write("ops: add sub mul scale transpose det inverse\n");
  process.exit(2);
}

const args = process.argv.slice(2);
const op = args[0];
if (op === undefined) usage();

const arity = {
  add: 3, sub: 3, mul: 3, scale: 3,
  transpose: 2, det: 2, inverse: 2,
};

if (!(op in arity) || args.length !== arity[op]) usage();

const NUMBER_RE = /^[+-]?(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?$/;

function run() {
  if (op === "scale") {
    const token = args[1].trim();
    if (!NUMBER_RE.test(token)) throw new Error("invalid scalar '" + args[1] + "'");
    const scalar = Number(token);
    if (!Number.isFinite(scalar)) throw new Error("invalid scalar '" + args[1] + "'");
    return eigen.format(eigen.scale(eigen.parseLiteral(args[2]), scalar));
  } else if (op === "det") {
    return eigen.formatNumber(eigen.det(eigen.parseLiteral(args[1])));
  } else if (op === "transpose") {
    return eigen.format(eigen.transpose(eigen.parseLiteral(args[1])));
  } else if (op === "inverse") {
    return eigen.format(eigen.inverse(eigen.parseLiteral(args[1])));
  } else {
    const a = eigen.parseLiteral(args[1]);
    const b = eigen.parseLiteral(args[2]);
    return eigen.format(eigen[op](a, b));
  }
}

try {
  process.stdout.write(run() + "\n");
} catch (err) {
  process.stderr.write("error: " + err.message + "\n");
  process.exit(1);
}
