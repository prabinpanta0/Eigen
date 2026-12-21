// CLI: eigen <op> <a> [b]  |  eigen scale <scalar> <a>
// ops: add sub mul scale transpose det inverse
// Matrices use the literal format "1,2;3,4" (rows ';', entries ',').
const eigen = @import("eigen.zig");
const std = @import("std");

fn usage() noreturn {
    std.debug.print("usage: eigen <op> <a> [b]\n", .{});
    std.debug.print("       eigen scale <scalar> <a>\n", .{});
    std.debug.print("ops: add sub mul scale transpose det inverse\n", .{});
    std.process.exit(2);
}

pub fn main(init: std.process.Init) !void {
    const alloc = init.arena.allocator();
    const io = init.io;
    const argv = init.minimal.args.toSlice(alloc) catch usage();

    if (argv.len < 2) usage();
    const op = argv[1];

    const Bin = enum { add, sub, mul, scale };
    const Un = enum { transpose, det, inverse };
    const arity3 = std.meta.stringToEnum(Bin, op) != null;
    const arity2 = std.meta.stringToEnum(Un, op) != null;
    if (arity3) {
        if (argv.len != 4) usage();
    } else if (arity2) {
        if (argv.len != 3) usage();
    } else {
        usage();
    }

    const result = run(alloc, op, argv) catch |err| {
        if (err == error.OutOfMemory) {
            std.debug.print("error: out of memory\n", .{});
        } else {
            std.debug.print("error: {s}\n", .{eigen.errorMessage(err)});
        }
        std.process.exit(1);
    };
    var buf: [4096]u8 = undefined;
    var fw = std.Io.File.stdout().writer(io, &buf);
    fw.interface.writeAll(result) catch {};
    fw.interface.writeAll("\n") catch {};
    fw.interface.flush() catch {};
}

fn run(alloc: std.mem.Allocator, op: []const u8, argv: []const [:0]const u8) eigen.EigenError![]u8 {
    if (std.mem.eql(u8, op, "scale")) {
        const s = std.fmt.parseFloat(f64, argv[2]) catch return error.BadLiteral;
        const a = try eigen.parseLiteral(alloc, argv[3]);
        return eigen.format(alloc, try eigen.scale(alloc, a, s));
    }
    if (std.mem.eql(u8, op, "det")) {
        const a = try eigen.parseLiteral(alloc, argv[2]);
        return eigen.formatNumber(alloc, try eigen.det(alloc, a));
    }
    if (std.mem.eql(u8, op, "transpose")) {
        const a = try eigen.parseLiteral(alloc, argv[2]);
        return eigen.format(alloc, try eigen.transpose(alloc, a));
    }
    if (std.mem.eql(u8, op, "inverse")) {
        const a = try eigen.parseLiteral(alloc, argv[2]);
        return eigen.format(alloc, try eigen.inverse(alloc, a));
    }
    const a = try eigen.parseLiteral(alloc, argv[2]);
    const b = try eigen.parseLiteral(alloc, argv[3]);
    const m = if (std.mem.eql(u8, op, "add"))
        try eigen.add(alloc, a, b)
    else if (std.mem.eql(u8, op, "sub"))
        try eigen.sub(alloc, a, b)
    else
        try eigen.mul(alloc, a, b);
    return eigen.format(alloc, m);
}
