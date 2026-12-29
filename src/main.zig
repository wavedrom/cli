const std = @import("std");
const Io = std.Io;
const build_options = @import("build_options");

const WdVm = opaque {};

extern fn wd_vm_create(bundle_js: [*]const u8, bundle_len: usize, err_out: *?[*:0]u8) ?*WdVm;
extern fn wd_vm_add_skin(vm: *WdVm, skin_js: [*]const u8, skin_len: usize, err_out: *?[*:0]u8) c_int;
extern fn wd_vm_render(vm: *WdVm, input_js: [*]const u8, input_len: usize, out_len: *usize, err_out: *?[*:0]u8) ?[*]u8;
extern fn wd_vm_destroy(vm: *WdVm) void;
extern fn wd_free(ptr: ?*anyopaque) void;

extern fn wd_svg_add_font(family: [*:0]const u8, bold: c_int, italic: c_int, data: [*]const u8, len: usize) c_int;
extern fn wd_svg_to_png(svg: [*]const u8, svg_len: usize, scale: f32, bg_rgba: u32, out_len: *usize, err_out: *?[*:0]u8) ?[*]u8;

const version = build_options.version;
const bundle_js = @embedFile("wavedrom.bundle.js");
const sans_font = @embedFile("fonts/LiberationSans-Regular.ttf");

const usage_text =
    \\Usage: wavedrom-cli -i <input> [-s <svg>] [-p <png>] [options]
    \\
    \\Options:
    \\  -i, --input <path>   path to the source (use '-' for stdin) [required]
    \\  -s, --svg <path>     path to the generated SVG
    \\  -p, --png <path>     path to the generated PNG
    \\      --skin <path>    path to a custom WaveDrom skin JS file
    \\      --scale <float>  PNG scale factor (default: 1.0)
    \\      --bg <color>     PNG background: transparent, white, black, #RRGGBB, #RRGGBBAA
    \\  -V, --version        Show version number
    \\  -h, --help           Show help
    \\
;

fn parseBgColor(raw: []const u8) !u32 {
    if (std.mem.eql(u8, raw, "transparent") or std.mem.eql(u8, raw, "none")) return 0x00000000;
    if (std.mem.eql(u8, raw, "white")) return 0xFFFFFFFF;
    if (std.mem.eql(u8, raw, "black")) return 0x000000FF;
    const hex = if (raw.len > 0 and raw[0] == '#') raw[1..] else raw;
    if (hex.len == 6) {
        const rgb = try std.fmt.parseInt(u32, hex, 16);
        return (rgb << 8) | 0xFF;
    }
    if (hex.len == 8) {
        return try std.fmt.parseInt(u32, hex, 16);
    }
    return error.InvalidColor;
}

fn registerEmbeddedFonts() void {
    _ = wd_svg_add_font("", 0, 0, sans_font.ptr, sans_font.len);
    _ = wd_svg_add_font("Helvetica", 0, 0, sans_font.ptr, sans_font.len);
    _ = wd_svg_add_font("sans-serif", 0, 0, sans_font.ptr, sans_font.len);
}

fn writeAllToFile(io: Io, path: []const u8, data: []const u8) !void {
    if (std.fs.path.dirname(path)) |dir_name| {
        if (dir_name.len > 0) {
            try Io.Dir.cwd().createDirPath(io, dir_name);
        }
    }
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = data });
}

fn readStdinAlloc(io: Io, allocator: std.mem.Allocator) ![]u8 {
    var buf: [4096]u8 = undefined;
    var reader = Io.File.stdin().reader(io, &buf);
    return try reader.interface.allocRemaining(allocator, .limited(16 * 1024 * 1024));
}

fn readInputAlloc(io: Io, allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    if (std.mem.eql(u8, path, "-")) {
        return try readStdinAlloc(io, allocator);
    }
    return try Io.Dir.cwd().readFileAlloc(io, path, allocator, .limited(16 * 1024 * 1024));
}

pub fn main(init: std.process.Init) !void {
    const allocator = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(allocator);

    var input_path: ?[]const u8 = null;
    var svg_path: ?[]const u8 = null;
    var png_path: ?[]const u8 = null;
    var skin_paths: std.ArrayList([]const u8) = .empty;
    var scale: f32 = 1.0;
    var bg_rgba: u32 = 0x00000000;

    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "--help")) {
            var stdout_buf: [1024]u8 = undefined;
            var stdout_w: Io.File.Writer = .init(.stdout(), io, &stdout_buf);
            try stdout_w.interface.writeAll(usage_text);
            try stdout_w.interface.flush();
            return;
        } else if (std.mem.eql(u8, arg, "-V") or std.mem.eql(u8, arg, "--version")) {
            var stdout_buf: [256]u8 = undefined;
            var stdout_w: Io.File.Writer = .init(.stdout(), io, &stdout_buf);
            try stdout_w.interface.print("{s}\n", .{version});
            try stdout_w.interface.flush();
            return;
        } else if (std.mem.eql(u8, arg, "-i") or std.mem.eql(u8, arg, "--input")) {
            i += 1;
            if (i >= args.len) {
                std.debug.print("Error: missing value for {s}\n", .{arg});
                std.process.exit(1);
            }
            input_path = args[i];
        } else if (std.mem.eql(u8, arg, "-s") or std.mem.eql(u8, arg, "--svg")) {
            i += 1;
            if (i >= args.len) {
                std.debug.print("Error: missing value for {s}\n", .{arg});
                std.process.exit(1);
            }
            svg_path = args[i];
        } else if (std.mem.eql(u8, arg, "-p") or std.mem.eql(u8, arg, "--png")) {
            i += 1;
            if (i >= args.len) {
                std.debug.print("Error: missing value for {s}\n", .{arg});
                std.process.exit(1);
            }
            png_path = args[i];
        } else if (std.mem.eql(u8, arg, "--skin")) {
            i += 1;
            if (i >= args.len) {
                std.debug.print("Error: missing value for {s}\n", .{arg});
                std.process.exit(1);
            }
            try skin_paths.append(allocator, args[i]);
        } else if (std.mem.eql(u8, arg, "--scale")) {
            i += 1;
            if (i >= args.len) {
                std.debug.print("Error: missing value for {s}\n", .{arg});
                std.process.exit(1);
            }
            scale = std.fmt.parseFloat(f32, args[i]) catch {
                std.debug.print("Error: invalid scale '{s}'\n", .{args[i]});
                std.process.exit(1);
            };
            if (!std.math.isFinite(scale) or scale <= 0.0) {
                std.debug.print("Error: scale must be a positive finite number\n", .{});
                std.process.exit(1);
            }
        } else if (std.mem.eql(u8, arg, "--bg")) {
            i += 1;
            if (i >= args.len) {
                std.debug.print("Error: missing value for {s}\n", .{arg});
                std.process.exit(1);
            }
            bg_rgba = parseBgColor(args[i]) catch {
                std.debug.print("Error: invalid color '{s}'\n", .{args[i]});
                std.process.exit(1);
            };
        } else {
            std.debug.print("Error: unknown option '{s}'\n{s}", .{ arg, usage_text });
            std.process.exit(1);
        }
    }

    const in_path = input_path orelse {
        std.debug.print("Error: missing required option --input\n{s}", .{usage_text});
        std.process.exit(1);
    };

    const input_src = readInputAlloc(io, allocator, in_path) catch |err| {
        std.debug.print("Error reading '{s}': {s}\n", .{ in_path, @errorName(err) });
        std.process.exit(1);
    };

    var err_ptr: ?[*:0]u8 = null;
    const vm = wd_vm_create(bundle_js.ptr, bundle_js.len, &err_ptr) orelse {
        if (err_ptr) |e| {
            std.debug.print("Error initializing VM: {s}\n", .{std.mem.span(e)});
            wd_free(e);
        } else {
            std.debug.print("Error initializing VM\n", .{});
        }
        std.process.exit(1);
    };
    defer wd_vm_destroy(vm);

    for (skin_paths.items) |skin_path| {
        const skin_src = Io.Dir.cwd().readFileAlloc(io, skin_path, allocator, .limited(16 * 1024 * 1024)) catch |err| {
            std.debug.print("Error reading skin '{s}': {s}\n", .{ skin_path, @errorName(err) });
            std.process.exit(1);
        };
        if (wd_vm_add_skin(vm, skin_src.ptr, skin_src.len, &err_ptr) == 0) {
            if (err_ptr) |e| {
                std.debug.print("Error loading skin '{s}': {s}\n", .{ skin_path, std.mem.span(e) });
                wd_free(e);
            } else {
                std.debug.print("Error loading skin '{s}'\n", .{skin_path});
            }
            std.process.exit(1);
        }
    }

    var svg_len: usize = 0;
    const svg_ptr = wd_vm_render(vm, input_src.ptr, input_src.len, &svg_len, &err_ptr) orelse {
        if (err_ptr) |e| {
            std.debug.print("Error rendering '{s}': {s}\n", .{ in_path, std.mem.span(e) });
            wd_free(e);
        } else {
            std.debug.print("Error rendering '{s}'\n", .{in_path});
        }
        std.process.exit(1);
    };
    defer wd_free(svg_ptr);

    const svg = svg_ptr[0..svg_len];

    if (svg_path) |out_path| {
        writeAllToFile(io, out_path, svg) catch |err| {
            std.debug.print("Error writing '{s}': {s}\n", .{ out_path, @errorName(err) });
            std.process.exit(1);
        };
    }

    if (png_path) |out_path| {
        registerEmbeddedFonts();

        var png_len: usize = 0;
        const png_ptr = wd_svg_to_png(svg.ptr, svg.len, scale, bg_rgba, &png_len, &err_ptr) orelse {
            if (err_ptr) |e| {
                std.debug.print("Error rendering PNG: {s}\n", .{std.mem.span(e)});
                wd_free(e);
            } else {
                std.debug.print("Error rendering PNG\n", .{});
            }
            std.process.exit(1);
        };
        defer wd_free(png_ptr);

        writeAllToFile(io, out_path, png_ptr[0..png_len]) catch |err| {
            std.debug.print("Error writing '{s}': {s}\n", .{ out_path, @errorName(err) });
            std.process.exit(1);
        };
    }

    if (svg_path == null and png_path == null) {
        var stdout_buf: [4096]u8 = undefined;
        var stdout_w: Io.File.Writer = .init(.stdout(), io, &stdout_buf);
        try stdout_w.interface.writeAll(svg);
        try stdout_w.interface.writeByte('\n');
        try stdout_w.interface.flush();
    }
}

test "parseBgColor" {
    try std.testing.expectEqual(@as(u32, 0x00000000), try parseBgColor("transparent"));
    try std.testing.expectEqual(@as(u32, 0x00000000), try parseBgColor("none"));
    try std.testing.expectEqual(@as(u32, 0xFFFFFFFF), try parseBgColor("white"));
    try std.testing.expectEqual(@as(u32, 0x000000FF), try parseBgColor("black"));
    try std.testing.expectEqual(@as(u32, 0xFF8800FF), try parseBgColor("#ff8800"));
    try std.testing.expectEqual(@as(u32, 0x11223344), try parseBgColor("#11223344"));
    try std.testing.expectError(error.InvalidColor, parseBgColor("nope"));
}

test "vm render svg and png" {
    var err_ptr: ?[*:0]u8 = null;
    const vm = wd_vm_create(bundle_js.ptr, bundle_js.len, &err_ptr) orelse {
        if (err_ptr) |e| wd_free(e);
        return error.VmInitFailed;
    };
    defer wd_vm_destroy(vm);

    // 1. Bare object literal
    const src1 = "{ signal: [{ name: 'clk', wave: 'p....' }] }";
    var svg_len: usize = 0;
    const svg_ptr = wd_vm_render(vm, src1.ptr, src1.len, &svg_len, &err_ptr) orelse {
        if (err_ptr) |e| wd_free(e);
        return error.RenderFailed;
    };
    defer wd_free(svg_ptr);
    const svg = svg_ptr[0..svg_len];
    try std.testing.expect(std.mem.startsWith(u8, svg, "<svg "));
    try std.testing.expect(std.mem.endsWith(u8, svg, "</svg>"));

    // 2. module.exports JS
    const src2 = "const w = '01'.repeat(3); module.exports = { signal: [{ name: 'd', wave: w }] };";
    var svg2_len: usize = 0;
    const svg2_ptr = wd_vm_render(vm, src2.ptr, src2.len, &svg2_len, &err_ptr) orelse {
        if (err_ptr) |e| wd_free(e);
        return error.RenderFailed;
    };
    defer wd_free(svg2_ptr);
    try std.testing.expect(std.mem.startsWith(u8, svg2_ptr[0..svg2_len], "<svg "));

    // 3. Infinite loop sandbox timeout
    const src3 = "while (true) {}";
    var svg3_len: usize = 0;
    const svg3_ptr = wd_vm_render(vm, src3.ptr, src3.len, &svg3_len, &err_ptr);
    try std.testing.expect(svg3_ptr == null);
    try std.testing.expect(err_ptr != null);
    if (err_ptr) |e| wd_free(e);

    // 4. SVG -> PNG rasterization
    registerEmbeddedFonts();
    var png_len: usize = 0;
    const png_ptr = wd_svg_to_png(svg.ptr, svg.len, 1.0, 0xFFFFFFFF, &png_len, &err_ptr) orelse {
        if (err_ptr) |e| wd_free(e);
        return error.PngFailed;
    };
    defer wd_free(png_ptr);
    try std.testing.expect(png_len > 8);
    try std.testing.expectEqualSlices(u8, "\x89PNG\r\n\x1a\n", png_ptr[0..8]);
}
