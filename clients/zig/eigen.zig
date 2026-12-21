// Pure-Zig dense matrix library (std only).
// Matrices are [][]f64 (rows of rows), allocated with the caller's allocator.
const std = @import("std");

pub const Matrix = [][]f64;

pub const EigenError = error{
    DimensionMismatch,
    NonSquare,
    Singular,
    Ragged,
    BadLiteral,
    NonFinite,
    OutOfMemory,
};

const PIVOT_REL_TOL: f64 = 1e-12;

pub fn rows(m: Matrix) usize {
    return m.len;
}
pub fn cols(m: Matrix) usize {
    return if (m.len == 0) 0 else m[0].len;
}

pub fn validate(m: Matrix) EigenError!void {
    if (m.len == 0) return error.Ragged;
    const c = m[0].len;
    if (c == 0) return error.Ragged;
    for (m) |row| {
        if (row.len != c) return error.Ragged;
        for (row) |v| {
            if (!std.math.isFinite(v)) return error.NonFinite;
        }
    }
}

fn allocMat(alloc: std.mem.Allocator, r: usize, c: usize) EigenError!Matrix {
    const m = alloc.alloc([]f64, r) catch return error.OutOfMemory;
    for (m) |*row| {
        row.* = alloc.alloc(f64, c) catch return error.OutOfMemory;
    }
    return m;
}

fn copyMat(alloc: std.mem.Allocator, a: Matrix) EigenError!Matrix {
    const out = try allocMat(alloc, rows(a), cols(a));
    for (out, 0..) |*orow, i| {
        @memcpy(orow.*, a[i]);
    }
    return out;
}

pub fn add(alloc: std.mem.Allocator, a: Matrix, b: Matrix) EigenError!Matrix {
    try validate(a);
    try validate(b);
    if (rows(a) != rows(b) or cols(a) != cols(b)) return error.DimensionMismatch;
    const out = try allocMat(alloc, rows(a), cols(a));
    for (out, 0..) |*orow, i| {
        for (orow.*, 0..) |*v, j| v.* = a[i][j] + b[i][j];
    }
    return out;
}

pub fn sub(alloc: std.mem.Allocator, a: Matrix, b: Matrix) EigenError!Matrix {
    try validate(a);
    try validate(b);
    if (rows(a) != rows(b) or cols(a) != cols(b)) return error.DimensionMismatch;
    const out = try allocMat(alloc, rows(a), cols(a));
    for (out, 0..) |*orow, i| {
        for (orow.*, 0..) |*v, j| v.* = a[i][j] - b[i][j];
    }
    return out;
}

pub fn mul(alloc: std.mem.Allocator, a: Matrix, b: Matrix) EigenError!Matrix {
    try validate(a);
    try validate(b);
    if (cols(a) != rows(b)) return error.DimensionMismatch;
    const out = try allocMat(alloc, rows(a), cols(b));
    for (out) |row| {
        @memset(row, 0);
    }
    for (out, 0..) |*orow, i| {
        for (a[i], 0..) |aik, k| {
            if (aik != 0) {
                for (orow.*, 0..) |*v, j| v.* += aik * b[k][j];
            }
        }
    }
    return out;
}

pub fn scale(alloc: std.mem.Allocator, a: Matrix, s: f64) EigenError!Matrix {
    try validate(a);
    if (!std.math.isFinite(s)) return error.NonFinite;
    const out = try allocMat(alloc, rows(a), cols(a));
    for (out, 0..) |*orow, i| {
        for (orow.*, 0..) |*v, j| v.* = a[i][j] * s;
    }
    return out;
}

pub fn transpose(alloc: std.mem.Allocator, a: Matrix) EigenError!Matrix {
    try validate(a);
    const out = try allocMat(alloc, cols(a), rows(a));
    for (out, 0..) |*orow, j| {
        for (orow.*, 0..) |*v, i| v.* = a[i][j];
    }
    return out;
}

fn requireSquare(a: Matrix) EigenError!usize {
    try validate(a);
    if (rows(a) != cols(a)) return error.NonSquare;
    return rows(a);
}

// Scale-aware pivot threshold: eps = 1e-12 * max|a_ij| of the input.
fn pivotEps(a: Matrix) f64 {
    var maxAbs: f64 = 0;
    for (a) |row| {
        for (row) |v| {
            const av = @abs(v);
            if (av > maxAbs) maxAbs = av;
        }
    }
    return PIVOT_REL_TOL * maxAbs;
}

// Determinant via Gaussian elimination with partial pivoting.
// Returns 0.0 when singular by the scale-aware policy.
pub fn det(alloc: std.mem.Allocator, a: Matrix) EigenError!f64 {
    const n = try requireSquare(a);
    const eps = pivotEps(a);
    const m = try copyMat(alloc, a);
    var result: f64 = 1.0;
    for (0..n) |col| {
        var pivot = col;
        var best = @abs(m[col][col]);
        for (col + 1..n) |r| {
            const v = @abs(m[r][col]);
            if (v > best) {
                best = v;
                pivot = r;
            }
        }
        if (best <= eps) return 0.0;
        if (pivot != col) {
            const tmp = m[col];
            m[col] = m[pivot];
            m[pivot] = tmp;
            result = -result;
        }
        const piv = m[col][col];
        result *= piv;
        for (col + 1..n) |r| {
            const factor = m[r][col] / piv;
            if (factor != 0) {
                for (col..n) |j| {
                    m[r][j] -= factor * m[col][j];
                }
            }
        }
    }
    if (!std.math.isFinite(result)) return error.NonFinite;
    return result;
}

// Inverse via Gauss-Jordan elimination with partial pivoting.
pub fn inverse(alloc: std.mem.Allocator, a: Matrix) EigenError!Matrix {
    const n = try requireSquare(a);
    const eps = pivotEps(a);
    const aug = try allocMat(alloc, n, 2 * n);
    for (aug, 0..) |*row, i| {
        @memcpy(row.*[0..n], a[i]);
        @memset(row.*[n..], 0);
        row.*[n + i] = 1.0;
    }
    for (0..n) |col| {
        var pivot = col;
        var best = @abs(aug[col][col]);
        for (col + 1..n) |r| {
            const v = @abs(aug[r][col]);
            if (v > best) {
                best = v;
                pivot = r;
            }
        }
        if (best <= eps) return error.Singular;
        if (pivot != col) {
            const tmp = aug[col];
            aug[col] = aug[pivot];
            aug[pivot] = tmp;
        }
        const piv = aug[col][col];
        for (aug[col]) |*v| v.* /= piv;
        for (aug, 0..) |*row, r| {
            if (r != col) {
                const factor = row.*[col];
                if (factor != 0) {
                    for (row.*, 0..) |*v, j| v.* -= factor * aug[col][j];
                }
            }
        }
    }
    const out = try allocMat(alloc, n, n);
    for (out, 0..) |*orow, i| {
        @memcpy(orow.*, aug[i][n .. 2 * n]);
    }
    try validate(out);
    return out;
}

// ---------------------------------------------------------------------------
// Literal format: "1,2;3,4" (rows ';', entries ',').
// ---------------------------------------------------------------------------

fn trim(s: []const u8) []const u8 {
    return std.mem.trim(u8, s, " \t\r\n");
}

pub fn parseLiteral(alloc: std.mem.Allocator, s: []const u8) EigenError!Matrix {
    const text = trim(s);
    if (text.len == 0) return error.BadLiteral;
    var row_strs = std.mem.splitScalar(u8, text, ';');
    var row_list = std.ArrayList([]f64).empty;
    while (row_strs.next()) |row_text| {
        const rt = trim(row_text);
        if (rt.len == 0) return error.BadLiteral;
        var entries = std.ArrayList(f64).empty;
        var it = std.mem.splitScalar(u8, rt, ',');
        while (it.next()) |tok| {
            const t = trim(tok);
            if (t.len == 0) return error.BadLiteral;
            const v = std.fmt.parseFloat(f64, t) catch return error.BadLiteral;
            if (!std.math.isFinite(v)) return error.BadLiteral;
            entries.append(alloc, v) catch return error.OutOfMemory;
        }
        if (entries.items.len == 0) return error.BadLiteral;
        row_list.append(alloc, entries.items) catch return error.OutOfMemory;
    }
    if (row_list.items.len == 0) return error.BadLiteral;
    try validate(row_list.items);
    return row_list.items;
}

pub fn formatNumber(alloc: std.mem.Allocator, value: f64) EigenError![]u8 {
    if (!std.math.isFinite(value)) return error.NonFinite;
    const v: f64 = if (value == 0) 0.0 else value; // normalize -0.0
    return std.fmt.allocPrint(alloc, "{d}", .{v}) catch return error.OutOfMemory;
}

pub fn format(alloc: std.mem.Allocator, m: Matrix) EigenError![]u8 {
    try validate(m);
    var row_strs = std.ArrayList([]u8).empty;
    for (m) |row| {
        var parts = std.ArrayList([]u8).empty;
        for (row) |v| {
            parts.append(alloc, try formatNumber(alloc, v)) catch return error.OutOfMemory;
        }
        const joined = std.mem.join(alloc, ",", parts.items) catch return error.OutOfMemory;
        row_strs.append(alloc, joined) catch return error.OutOfMemory;
    }
    return std.mem.join(alloc, ";", row_strs.items) catch return error.OutOfMemory;
}

pub fn errorMessage(err: EigenError) []const u8 {
    return switch (err) {
        error.DimensionMismatch => "dimension mismatch",
        error.NonSquare => "requires a square matrix",
        error.Singular => "singular matrix: no inverse exists",
        error.Ragged => "ragged matrix: rows have different lengths",
        error.BadLiteral => "malformed matrix literal",
        error.NonFinite => "non-finite value",
        error.OutOfMemory => "out of memory",
    };
}
