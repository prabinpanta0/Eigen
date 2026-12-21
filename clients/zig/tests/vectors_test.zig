// Runs the shared Eigen test vectors with plain Zig (no test framework).
// Usage: eigen-vectors-test [path-to-vectors.txt]
// Default "../../tests/vectors.txt" is relative to the clients/zig cwd.
const eigen = @import("eigen");
const std = @import("std");

const Reader = struct {
    toks: []const []const u8,
    pos: usize = 0,

    fn peek(self: *Reader) ?[]const u8 {
        if (self.pos >= self.toks.len) return null;
        return self.toks[self.pos];
    }
    fn next(self: *Reader) ?[]const u8 {
        const t = self.peek();
        self.pos += 1;
        return t;
    }
    fn nextNumber(self: *Reader) ?f64 {
        const t = self.next() orelse return null;
        return std.fmt.parseFloat(f64, t) catch null;
    }
    fn nextDim(self: *Reader) ?usize {
        const t = self.next() orelse return null;
        return std.fmt.parseInt(usize, t, 10) catch null;
    }
    fn readMatrix(self: *Reader, alloc: std.mem.Allocator) ?eigen.Matrix {
        const r = self.nextDim() orelse return null;
        const c = self.nextDim() orelse return null;
        const m = alloc.alloc([]f64, r) catch return null;
        for (m) |*row| {
            row.* = alloc.alloc(f64, c) catch return null;
            for (row.*) |*v| {
                v.* = self.nextNumber() orelse return null;
            }
        }
        return m;
    }
};

fn isOption(tok: []const u8) bool {
    const eq = std.mem.indexOfScalar(u8, tok, '=') orelse return false;
    if (eq == 0) return false;
    for (tok[0..eq]) |ch| {
        if (!std.ascii.isAlphanumeric(ch) and ch != '_') return false;
    }
    return true;
}

fn matricesClose(got: eigen.Matrix, expected: eigen.Matrix, tol: f64) bool {
    if (got.len != expected.len) return false;
    for (expected, 0..) |erow, i| {
        const grow = got[i];
        if (grow.len != erow.len) return false;
        for (erow, 0..) |ev, j| {
            const v = grow[j];
            if (!std.math.isFinite(v)) return false;
            if (@abs(v - ev) > tol) return false;
        }
    }
    return true;
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const alloc = init.arena.allocator();
    const argv = try init.minimal.args.toSlice(alloc);
    const path: []const u8 = if (argv.len > 1) argv[1] else "../../tests/vectors.txt";

    const content = std.Io.Dir.cwd().readFileAlloc(io, path, alloc, .limited(32 * 1024 * 1024)) catch |err| {
        std.debug.print("error: cannot open vectors file '{s}': {s}\n", .{ path, @errorName(err) });
        std.process.exit(1);
    };

    var toks: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        var words = std.mem.tokenizeAny(u8, line, " \t\r");
        while (words.next()) |t| {
            toks.append(alloc, t) catch return error.OutOfMemory;
        }
    }

    var r: Reader = .{ .toks = toks.items };

    var out_buf: [4096]u8 = undefined;
    var fw = std.Io.File.stdout().writer(io, &out_buf);
    const out = &fw.interface;

    var passed: usize = 0;
    var failed: usize = 0;

    while (r.peek()) |_| {
        const kw = r.next().?;
        if (!std.mem.eql(u8, kw, "case")) {
            std.debug.print("error: expected 'case', got '{s}'\n", .{kw});
            std.process.exit(1);
        }
        const name = r.next() orelse "";
        const op = r.next() orelse "";
        const status = r.next() orelse "";
        var tol: f64 = 1e-9;
        var scalar: f64 = 0;
        while (r.peek()) |p| {
            if (!isOption(p)) break;
            _ = r.next().?;
            const eq = std.mem.indexOfScalar(u8, p, '=').?;
            const k = p[0..eq];
            const v = std.fmt.parseFloat(f64, p[eq + 1 ..]) catch break;
            if (std.mem.eql(u8, k, "tol")) tol = v;
            if (std.mem.eql(u8, k, "scalar")) scalar = v;
        }
        if (!std.mem.eql(u8, r.next() orelse "", "a")) {
            std.debug.print("error: expected 'a' in case {s}\n", .{name});
            std.process.exit(1);
        }
        const a = r.readMatrix(alloc) orelse {
            std.debug.print("error: malformed matrix 'a' in case {s}\n", .{name});
            std.process.exit(1);
        };
        var b: ?eigen.Matrix = null;
        if (std.mem.eql(u8, r.peek() orelse "", "b")) {
            _ = r.next().?;
            b = r.readMatrix(alloc);
        }
        var expected: ?eigen.Matrix = null;
        if (std.mem.eql(u8, r.peek() orelse "", "expect")) {
            _ = r.next().?;
            expected = r.readMatrix(alloc);
        }
        if (std.mem.eql(u8, r.peek() orelse "", "end")) _ = r.next().?;

        var ok_call = true;
        var result: ?eigen.Matrix = null;
        var det_value: f64 = 0;

        if (std.mem.eql(u8, op, "det")) {
            if (eigen.det(alloc, a)) |d| det_value = d else |_| ok_call = false;
        } else if (std.mem.eql(u8, op, "add")) {
            if (b) |bm| {
                if (eigen.add(alloc, a, bm)) |m| result = m else |_| ok_call = false;
            } else ok_call = false;
        } else if (std.mem.eql(u8, op, "sub")) {
            if (b) |bm| {
                if (eigen.sub(alloc, a, bm)) |m| result = m else |_| ok_call = false;
            } else ok_call = false;
        } else if (std.mem.eql(u8, op, "mul")) {
            if (b) |bm| {
                if (eigen.mul(alloc, a, bm)) |m| result = m else |_| ok_call = false;
            } else ok_call = false;
        } else if (std.mem.eql(u8, op, "scale")) {
            if (eigen.scale(alloc, a, scalar)) |m| result = m else |_| ok_call = false;
        } else if (std.mem.eql(u8, op, "transpose")) {
            if (eigen.transpose(alloc, a)) |m| result = m else |_| ok_call = false;
        } else if (std.mem.eql(u8, op, "inverse")) {
            if (eigen.inverse(alloc, a)) |m| result = m else |_| ok_call = false;
        } else {
            ok_call = false;
        }

        var case_ok = false;
        if (std.mem.eql(u8, status, "error")) {
            case_ok = !ok_call;
        } else if (std.mem.eql(u8, status, "ok")) {
            if (ok_call) {
                if (std.mem.eql(u8, op, "det")) {
                    if (expected) |e| {
                        if (e.len == 1 and e[0].len == 1 and
                            std.math.isFinite(det_value) and
                            @abs(det_value - e[0][0]) <= tol) case_ok = true;
                    }
                } else if (result) |m| {
                    if (expected) |e| {
                        case_ok = matricesClose(m, e, tol);
                    }
                }
            }
        }

        if (case_ok) {
            out.print("ok {s}\n", .{name}) catch {};
            passed += 1;
        } else {
            out.print("FAIL {s}\n", .{name}) catch {};
            failed += 1;
        }
    }

    out.print("{d} passed, {d} failed, {d} total\n", .{ passed, failed, passed + failed }) catch {};
    out.flush() catch {};
    if (failed > 0) std.process.exit(1);
}
