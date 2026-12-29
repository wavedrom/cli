const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const version = b.option([]const u8, "version", "CLI version string") orelse "4.0.0-dev";

    const options = b.addOptions();
    options.addOption([]const u8, "version", version);

    const qjs_dep = b.dependency("quickjs_ng", .{});
    const lunasvg_dep = b.dependency("lunasvg", .{});

    const is_windows = target.result.os.tag == .windows;

    const c_flags: []const []const u8 = if (is_windows)
        &.{
            "-std=c11",
            "-D_GNU_SOURCE",
            "-DWIN32_LEAN_AND_MEAN",
            "-D_WIN32_WINNT=0x0601",
            "-DPLUTOVG_BUILD_STATIC",
            "-Wno-unused-parameter",
            "-Wno-sign-compare",
        }
    else
        &.{
            "-std=c11",
            "-D_GNU_SOURCE",
            "-DPLUTOVG_BUILD_STATIC",
            "-Wno-unused-parameter",
            "-Wno-sign-compare",
        };

    const cpp_flags: []const []const u8 = &.{
        "-std=c++17",
        "-DLUNASVG_BUILD_STATIC",
        "-DPLUTOVG_BUILD_STATIC",
        "-Wno-unused-parameter",
        "-Wno-sign-compare",
    };

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .link_libcpp = true,
        .imports = &.{
            .{ .name = "build_options", .module = options.createModule() },
        },
    });

    exe_mod.addIncludePath(qjs_dep.path(""));
    exe_mod.addIncludePath(lunasvg_dep.path("include"));
    exe_mod.addIncludePath(lunasvg_dep.path("source"));
    exe_mod.addIncludePath(lunasvg_dep.path("plutovg/include"));
    exe_mod.addIncludePath(lunasvg_dep.path("plutovg/source"));
    exe_mod.addIncludePath(b.path("src"));

    // QuickJS-ng (pure C)
    exe_mod.addCSourceFiles(.{
        .root = qjs_dep.path(""),
        .files = &.{
            "dtoa.c",
            "libregexp.c",
            "libunicode.c",
            "quickjs.c",
        },
        .flags = c_flags,
    });

    exe_mod.addCSourceFile(.{
        .file = b.path("src/qjs_bridge.c"),
        .flags = c_flags,
    });

    // PlutoVG (pure C, bundled in lunasvg)
    exe_mod.addCSourceFiles(.{
        .root = lunasvg_dep.path("plutovg/source"),
        .files = &.{
            "plutovg-blend.c",
            "plutovg-canvas.c",
            "plutovg-font.c",
            "plutovg-ft-math.c",
            "plutovg-ft-raster.c",
            "plutovg-ft-stroker.c",
            "plutovg-matrix.c",
            "plutovg-paint.c",
            "plutovg-path.c",
            "plutovg-rasterize.c",
            "plutovg-surface.c",
        },
        .flags = c_flags,
    });

    // LunaSVG (C++17)
    exe_mod.addCSourceFiles(.{
        .root = lunasvg_dep.path("source"),
        .files = &.{
            "graphics.cpp",
            "lunasvg.cpp",
            "svgelement.cpp",
            "svggeometryelement.cpp",
            "svglayoutstate.cpp",
            "svgpaintelement.cpp",
            "svgparser.cpp",
            "svgproperty.cpp",
            "svgrenderstate.cpp",
            "svgtextelement.cpp",
        },
        .flags = cpp_flags,
    });

    exe_mod.addCSourceFile(.{
        .file = b.path("src/svg_png.cpp"),
        .flags = cpp_flags,
    });

    if (!is_windows) {
        exe_mod.linkSystemLibrary("m", .{});
    }

    const exe = b.addExecutable(.{
        .name = "wavedrom-cli",
        .root_module = exe_mod,
    });

    b.installArtifact(exe);

    const run_step = b.step("run", "Run wavedrom-cli");
    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });
    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run unit & integration tests");
    test_step.dependOn(&run_exe_tests.step);
}
