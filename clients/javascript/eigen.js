// Pure-JavaScript (Node, stdlib only) dense matrix library.
// Matrices are arrays of rows of numbers: [[1, 2], [3, 4]].
// Literal format: rows by ';', entries by ',' e.g. "1,2;3,4".

"use strict";

const PIVOT_REL_TOL = 1e-12;

function fail(msg) {
  throw new Error(msg);
}

function isFiniteNumber(v) {
  return typeof v === "number" && Number.isFinite(v);
}

function validate(m) {
  if (!Array.isArray(m) || m.length === 0) {
    fail("matrix must be a non-empty array of rows");
  }
  let cols = null;
  for (let i = 0; i < m.length; i++) {
    const row = m[i];
    if (!Array.isArray(row) || row.length === 0) {
      fail("matrix rows must be non-empty arrays of numbers");
    }
    if (cols === null) {
      cols = row.length;
    } else if (row.length !== cols) {
      fail("ragged matrix: rows have different lengths");
    }
    for (let j = 0; j < row.length; j++) {
      if (!isFiniteNumber(row[j])) {
        fail("matrix entry must be a finite number");
      }
    }
  }
  return { rows: m.length, cols: cols };
}

function shape(d) {
  return d.rows + "x" + d.cols;
}

function copy(m) {
  return m.map((row) => row.map((v) => v + 0.0));
}

function add(a, b) {
  const da = validate(a);
  const db = validate(b);
  if (da.rows !== db.rows || da.cols !== db.cols) {
    fail("dimension mismatch in add: " + shape(da) + " vs " + shape(db));
  }
  const out = a.map((row, i) => row.map((v, j) => v + b[i][j]));
  validate(out);
  return out;
}

function sub(a, b) {
  const da = validate(a);
  const db = validate(b);
  if (da.rows !== db.rows || da.cols !== db.cols) {
    fail("dimension mismatch in sub: " + shape(da) + " vs " + shape(db));
  }
  const out = a.map((row, i) => row.map((v, j) => v - b[i][j]));
  validate(out);
  return out;
}

function mul(a, b) {
  const da = validate(a);
  const db = validate(b);
  if (da.cols !== db.rows) {
    fail("dimension mismatch in mul: " + shape(da) + " vs " + shape(db));
  }
  const out = [];
  for (let i = 0; i < da.rows; i++) {
    const row = new Array(db.cols).fill(0);
    for (let k = 0; k < da.cols; k++) {
      const aik = a[i][k];
      if (aik !== 0) {
        for (let j = 0; j < db.cols; j++) {
          row[j] += aik * b[k][j];
        }
      }
    }
    out.push(row);
  }
  validate(out);
  return out;
}

function scale(a, s) {
  const da = validate(a);
  if (!isFiniteNumber(s)) {
    fail("scalar must be a finite number");
  }
  const out = a.map((row) => row.map((v) => v * s));
  validate(out);
  return out;
}

function transpose(a) {
  const da = validate(a);
  const out = [];
  for (let j = 0; j < da.cols; j++) {
    const row = [];
    for (let i = 0; i < da.rows; i++) row.push(a[i][j]);
    out.push(row);
  }
  validate(out);
  return out;
}

function requireSquare(a, op) {
  const d = validate(a);
  if (d.rows !== d.cols) {
    fail(op + " requires a square matrix, got " + shape(d));
  }
  return d.rows;
}

// Scale-aware pivot threshold: eps = 1e-12 * max|a_ij| over the input.
function pivotEps(a, n) {
  let scale = 0;
  for (let i = 0; i < n; i++) {
    for (let j = 0; j < n; j++) {
      const v = Math.abs(a[i][j]);
      if (v > scale) scale = v;
    }
  }
  return PIVOT_REL_TOL * scale;
}

function det(a) {
  const n = requireSquare(a, "det");
  const eps = pivotEps(a, n);
  const m = copy(a);
  let result = 1.0;
  for (let col = 0; col < n; col++) {
    let pivot = col;
    let best = Math.abs(m[col][col]);
    for (let r = col + 1; r < n; r++) {
      const v = Math.abs(m[r][col]);
      if (v > best) { best = v; pivot = r; }
    }
    if (best <= eps) return 0.0;
    if (pivot !== col) {
      const tmp = m[col]; m[col] = m[pivot]; m[pivot] = tmp;
      result = -result;
    }
    const piv = m[col][col];
    result = result * piv;
    for (let r = col + 1; r < n; r++) {
      const factor = m[r][col] / piv;
      if (factor !== 0) {
        for (let j = col; j < n; j++) m[r][j] -= factor * m[col][j];
      }
    }
  }
  if (!isFiniteNumber(result)) fail("det result must be a finite number");
  return result;
}

function inverse(a) {
  const n = requireSquare(a, "inverse");
  const eps = pivotEps(a, n);
  const aug = [];
  for (let i = 0; i < n; i++) {
    const row = [];
    for (let j = 0; j < n; j++) row.push(a[i][j] + 0.0);
    for (let j = 0; j < n; j++) row.push(i === j ? 1.0 : 0.0);
    aug.push(row);
  }
  for (let col = 0; col < n; col++) {
    let pivot = col;
    let best = Math.abs(aug[col][col]);
    for (let r = col + 1; r < n; r++) {
      const v = Math.abs(aug[r][col]);
      if (v > best) { best = v; pivot = r; }
    }
    if (best <= eps) fail("singular matrix: no inverse exists");
    if (pivot !== col) {
      const tmp = aug[col]; aug[col] = aug[pivot]; aug[pivot] = tmp;
    }
    const piv = aug[col][col];
    for (let j = 0; j < 2 * n; j++) aug[col][j] /= piv;
    for (let r = 0; r < n; r++) {
      if (r !== col) {
        const factor = aug[r][col];
        if (factor !== 0) {
          for (let j = 0; j < 2 * n; j++) aug[r][j] -= factor * aug[col][j];
        }
      }
    }
  }
  const out = aug.map((row) => row.slice(n));
  validate(out);
  return out;
}

// ---------------------------------------------------------------------------
// Numbers and CLI literals: rows by ';', entries by ',' e.g. "1,2;3,4".
// Also accepts bracketed forms "[1,2;3,4]" and "[[1,2],[3,4]]".
// ---------------------------------------------------------------------------

function formatNumber(value) {
  if (!isFiniteNumber(value)) fail("value to format must be a finite number");
  if (value === 0) return "0"; // also normalizes -0
  if (Number.isInteger(value) && Math.abs(value) < 1e15) {
    return String(value);
  }
  if (value === Math.floor(value) && Math.abs(value) < 1e15) {
    return value.toFixed(0);
  }
  return String(Number(value.toPrecision(12)));
}

function format(m) {
  const d = validate(m);
  const rows = [];
  for (let i = 0; i < d.rows; i++) {
    rows.push(m[i].map(formatNumber).join(","));
  }
  return rows.join(";");
}

const NUMBER_RE = /^[+-]?(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?$/;

function trim(s) { return s.trim(); }

function parseLiteral(s) {
  if (typeof s !== "string") fail("matrix literal must be a string");
  let text = trim(s);
  if (text === "") fail("empty matrix literal");
  let rowTexts;
  if (text.startsWith("[")) {
    if (!text.endsWith("]")) fail("malformed bracketed matrix literal");
    let inner = trim(text.slice(1, -1));
    if (inner.startsWith("[")) {
      // [[r1],[r2],...]
      if (!inner.endsWith("]")) fail("malformed bracketed matrix literal");
      inner = trim(inner.slice(1, -1));
      // rows are separated by "],[" (whitespace tolerated)
      const parts = inner.split(/\]\s*,\s*\[/);
      rowTexts = parts.map((p) => {
        const t = trim(p);
        if (t.startsWith("[") || t.endsWith("]")) fail("malformed bracketed matrix literal");
        return t;
      });
      // Single-row nested form "[[1,2]]": parts has no brackets left.
      if (rowTexts.length === 1 && (inner.includes("[") || inner.includes("]"))) {
        fail("malformed bracketed matrix literal");
      }
    } else {
      if (inner.includes("[") || inner.includes("]")) fail("malformed bracketed matrix literal");
      rowTexts = inner.split(";");
    }
  } else if (text.includes("[") || text.includes("]")) {
    fail("malformed matrix literal");
  } else {
    rowTexts = text.split(";");
  }
  const rows = [];
  for (const rowText of rowTexts) {
    if (trim(rowText) === "") fail("empty row in matrix literal");
    const entries = rowText.split(",");
    const row = [];
    for (const e of entries) {
      const token = trim(e);
      if (token === "") fail("empty entry in matrix literal");
      if (!NUMBER_RE.test(token)) fail("bad number '" + token + "' in matrix literal");
      const v = Number(token);
      if (!isFiniteNumber(v)) fail("bad number '" + token + "' in matrix literal");
      row.push(v);
    }
    rows.push(row);
  }
  validate(rows);
  return rows;
}

module.exports = {
  add: add,
  sub: sub,
  mul: mul,
  scale: scale,
  transpose: transpose,
  det: det,
  determinant: det,
  inverse: inverse,
  inv: inverse,
  format: format,
  formatNumber: formatNumber,
  parseLiteral: parseLiteral,
  validate: validate,
};
