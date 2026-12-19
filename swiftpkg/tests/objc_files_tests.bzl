"""Tests for `objc_files` module."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//swiftpkg/internal:objc_files.bzl", "objc_files")

def _parse_for_import_test(ctx):
    env = unittest.begin(ctx)

    tests = [
        struct(
            msg = "no line",
            line = None,
            exp = None,
        ),
        struct(
            msg = "empty line",
            line = "",
            exp = None,
        ),
        struct(
            msg = "line with the word import",
            line = """\
  return @"this is not an import";
""",
            exp = None,
        ),
        struct(
            msg = "#import dir/header with brackets, is framework",
            line = """\
#import <CoreTelephony/CTCarrier.h>
""",
            exp = "CoreTelephony",
        ),
        struct(
            msg = "#    import, the pound is not adjacent to import ",
            line = """\
#    import <SystemConfiguration/SystemConfiguration.h>
""",
            exp = "SystemConfiguration",
        ),
        struct(
            msg = "#import header with brackets",
            line = """\
#import <TargetConditionals.h>
""",
            exp = None,
        ),
        struct(
            msg = "#import dir/header with quotes",
            line = """\
#import "Interop/Analytics/Public/FIRAnalyticsInterop.h"
""",
            exp = None,
        ),
        struct(
            msg = "@import, is framework",
            line = """\
@import UIKit;
""",
            exp = "UIKit",
        ),
    ]
    for t in tests:
        actual = objc_files.parse_for_import(t.line)
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

parse_for_import_test = unittest.make(_parse_for_import_test)

def new_stub_repository_ctx(file_contents = {}):
    def read(path):
        return file_contents.get(path, "")

    return struct(
        read = read,
    )

def _collect_src_info_test(ctx):
    env = unittest.begin(ctx)

    root_path = "/path/to/target"

    tests = [
        struct(
            msg = "target with #imports",
            srcs = ["Foo.h", "Foo.m", "Bar.h", "Bar.m"],
            file_contents = {
                "Bar.h": """\
#import <Foundation/Foundation.h>
#import <XCTest/XCTest.h>
""",
                "Foo.h": """\
#import <Foundation/Foundation.h>
#import <CoreTelephony/CTCarrier.h>
""",
            },
            exp = objc_files.new_src_info(
                frameworks = ["CoreTelephony", "Foundation"],
                all_imports = {
                    "CoreTelephony": ["Foo.h"],
                    "Foundation": ["Foo.h", "Bar.h"],
                    "XCTest": ["Bar.h"],
                },
            ),
        ),
        struct(
            msg = "target with @imports",
            srcs = ["Foo.h", "Foo.m", "Bar.h", "Bar.m"],
            file_contents = {
                "Bar.h": """\
@import Foundation;
""",
                "Foo.h": """\
@import Foundation;
@import CoreTelephony;
""",
            },
            exp = objc_files.new_src_info(
                frameworks = ["CoreTelephony", "Foundation"],
                all_imports = {
                    "CoreTelephony": ["Foo.h"],
                    "Foundation": ["Foo.h", "Bar.h"],
                },
            ),
        ),
    ]
    for t in tests:
        stub_repository_ctx = new_stub_repository_ctx(
            file_contents = {
                paths.normalize(paths.join(root_path, fname)): cnts
                for fname, cnts in getattr(t, "file_contents", {}).items()
            },
        )
        actual = objc_files.collect_src_info(
            repository_ctx = stub_repository_ctx,
            root_path = root_path,
            srcs = t.srcs,
        )
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

collect_src_info_test = unittest.make(_collect_src_info_test)

def _active_lines_test(ctx):
    env = unittest.begin(ctx)

    # Notes on the output format:
    # - Starlark's splitlines() does not add a trailing empty string for a
    #   trailing newline, so the last "" is not in the output.
    # - Directive lines (e.g. #if, #ifdef) for a disabled branch are
    #   themselves filtered out; only #elif/#else/#endif that mark the
    #   boundary between branches or close a block are kept.

    tests = [
        struct(
            msg = "no directives — all lines kept",
            contents = """\
#import <Foundation/Foundation.h>
NSLog(@"hello");
""",
            defines = {},
            exp = ["#import <Foundation/Foundation.h>", 'NSLog(@"hello");'],
        ),
        struct(
            msg = "disabled branch skipped, unconditional import kept",
            contents = """\
#if PERMISSION_EVENTS
#import <EventKit/EventKit.h>
#endif
#import <Foundation/Foundation.h>
""",
            defines = {"PERMISSION_EVENTS": "0"},
            exp = ["#endif", "#import <Foundation/Foundation.h>"],
        ),
        struct(
            msg = "enabled branch kept",
            contents = """\
#if PERMISSION_EVENTS
#import <EventKit/EventKit.h>
#endif
""",
            defines = {"PERMISSION_EVENTS": "1"},
            exp = [
                "#if PERMISSION_EVENTS",
                "#import <EventKit/EventKit.h>",
                "#endif",
            ],
        ),
        struct(
            msg = "unknown define keeps branch conservatively",
            contents = """\
#if PERMISSION_EVENTS
#import <EventKit/EventKit.h>
#endif
""",
            defines = {},
            exp = [
                "#if PERMISSION_EVENTS",
                "#import <EventKit/EventKit.h>",
                "#endif",
            ],
        ),
        struct(
            msg = "else branch taken when if is disabled",
            contents = """\
#if PERMISSION_EVENTS
#import <EventKit/EventKit.h>
#else
#import <Foundation/Foundation.h>
#endif
""",
            defines = {"PERMISSION_EVENTS": "0"},
            exp = ["#else", "#import <Foundation/Foundation.h>", "#endif"],
        ),
        struct(
            msg = "elif: first branch disabled, second enabled",
            contents = """\
#if FOO
#import <EventKit/EventKit.h>
#elif BAR
#import <Foundation/Foundation.h>
#endif
""",
            defines = {"BAR": "1", "FOO": "0"},
            exp = ["#elif BAR", "#import <Foundation/Foundation.h>", "#endif"],
        ),
        struct(
            msg = "negated-zero define is true, branch kept",
            contents = """\
#if !PERMISSION_EVENTS
#import <Foundation/Foundation.h>
#endif
""",
            defines = {"PERMISSION_EVENTS": "0"},
            exp = [
                "#if !PERMISSION_EVENTS",
                "#import <Foundation/Foundation.h>",
                "#endif",
            ],
        ),
        struct(
            msg = "OR of disabled defines stays disabled",
            contents = """\
#if PERMISSION_EVENTS || PERMISSION_ASSISTANT
#import <EventKit/EventKit.h>
#endif
""",
            defines = {"PERMISSION_ASSISTANT": "0", "PERMISSION_EVENTS": "0"},
            exp = ["#endif"],
        ),
        struct(
            msg = "OR with one unknown keeps branch conservatively",
            contents = """\
#if PERMISSION_EVENTS || SOME_HEADER_MACRO
#import <EventKit/EventKit.h>
#endif
""",
            defines = {"PERMISSION_EVENTS": "0"},
            exp = [
                "#if PERMISSION_EVENTS || SOME_HEADER_MACRO",
                "#import <EventKit/EventKit.h>",
                "#endif",
            ],
        ),
        struct(
            msg = "ifdef with unknown name keeps branch conservatively",
            contents = """\
#ifdef PERMISSION_EVENTS
#import <EventKit/EventKit.h>
#endif
""",
            defines = {},
            exp = [
                "#ifdef PERMISSION_EVENTS",
                "#import <EventKit/EventKit.h>",
                "#endif",
            ],
        ),
        struct(
            msg = "ifdef with defined name keeps branch",
            contents = """\
#ifdef PERMISSION_EVENTS
#import <EventKit/EventKit.h>
#endif
""",
            defines = {"PERMISSION_EVENTS": "1"},
            exp = [
                "#ifdef PERMISSION_EVENTS",
                "#import <EventKit/EventKit.h>",
                "#endif",
            ],
        ),
        struct(
            msg = "ifndef disabled when name is defined",
            contents = """\
#ifndef PERMISSION_EVENTS
#import <Foundation/Foundation.h>
#endif
""",
            defines = {"PERMISSION_EVENTS": "0"},
            exp = ["#endif"],
        ),
    ]
    for t in tests:
        actual = objc_files.active_lines(t.contents, t.defines)
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

active_lines_test = unittest.make(_active_lines_test)

def _target_defines_test(ctx):
    env = unittest.begin(ctx)

    # Build minimal build_setting stubs to avoid importing pkginfos.
    def _bs(values, condition = None):
        return struct(kind = "define", values = values, condition = condition)

    def _ufs(values):
        return struct(kind = "unsafe_flags", values = values, condition = None)

    def _cs(defines = [], unsafe_flags = []):
        return struct(defines = defines, unsafe_flags = unsafe_flags)

    def _cond():
        return struct(platforms = ["ios"], configuration = None, traits = [])

    tests = [
        struct(
            msg = "None clang_settings",
            clang_settings = None,
            exp = {},
        ),
        struct(
            msg = "unconditional define without value",
            clang_settings = _cs(defines = [_bs(["PERMISSION_EVENTS"])]),
            exp = {"PERMISSION_EVENTS": "1"},
        ),
        struct(
            msg = "unconditional define with value",
            clang_settings = _cs(defines = [_bs(["PERMISSION_EVENTS=0"])]),
            exp = {"PERMISSION_EVENTS": "0"},
        ),
        struct(
            msg = "conditional define is excluded",
            clang_settings = _cs(defines = [
                _bs(["PERMISSION_EVENTS=0"], condition = _cond()),
            ]),
            exp = {},
        ),
        struct(
            msg = "mixed: unconditional kept, conditional dropped",
            clang_settings = _cs(defines = [
                _bs(["ALWAYS=1"]),
                _bs(["COND=0"], condition = _cond()),
            ]),
            exp = {"ALWAYS": "1"},
        ),
        struct(
            msg = "name also defined conditionally is excluded",
            clang_settings = _cs(defines = [
                _bs(["FOO=0"]),
                _bs(["FOO=1"], condition = _cond()),
            ]),
            exp = {},
        ),
        struct(
            msg = "cxxSettings define overrides cSettings: excluded",
            clang_settings = _cs(defines = [_bs(["FOO=0"])]),
            cxx_settings = _cs(defines = [_bs(["FOO=1"])]),
            exp = {},
        ),
        struct(
            msg = "cxxSettings define does not remove unrelated cSettings name",
            clang_settings = _cs(defines = [_bs(["FOO=0"]), _bs(["BAR=1"])]),
            cxx_settings = _cs(defines = [_bs(["FOO=1"])]),
            exp = {"BAR": "1"},
        ),
        struct(
            msg = "unsafeFlags -D in cSettings excludes the name",
            clang_settings = _cs(
                defines = [_bs(["FOO=0"])],
                unsafe_flags = [_ufs(["-DFOO=1", "-Wall"])],
            ),
            exp = {},
        ),
        struct(
            msg = "unsafeFlags -U in cSettings excludes the name",
            clang_settings = _cs(
                defines = [_bs(["FOO=0"])],
                unsafe_flags = [_ufs(["-UFOO"])],
            ),
            exp = {},
        ),
        struct(
            msg = "unsafeFlags -D in cxxSettings excludes the cSettings name",
            clang_settings = _cs(defines = [_bs(["FOO=0"])]),
            cxx_settings = _cs(unsafe_flags = [_ufs(["-DFOO=2"])]),
            exp = {},
        ),
        struct(
            msg = "unsafeFlags -D does not remove unrelated name",
            clang_settings = _cs(
                defines = [_bs(["FOO=0"]), _bs(["BAR=1"])],
                unsafe_flags = [_ufs(["-DFOO=1"])],
            ),
            exp = {"BAR": "1"},
        ),
    ]
    for t in tests:
        actual = objc_files.target_defines(
            t.clang_settings,
            getattr(t, "cxx_settings", None),
        )
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

target_defines_test = unittest.make(_target_defines_test)

def _has_objc_srcs_test(ctx):
    env = unittest.begin(ctx)

    tests = [
        struct(
            msg = "has entries",
            srcs = [],
            exp = False,
        ),
        struct(
            msg = "has .m file",
            srcs = ["foo.h", "foo.m"],
            exp = True,
        ),
        struct(
            msg = "has .mm file",
            srcs = ["foo.h", "foo.mm"],
            exp = True,
        ),
        struct(
            msg = "has no objc srcs",
            srcs = ["foo.h", "foo.c"],
            exp = False,
        ),
    ]
    for t in tests:
        actual = objc_files.has_objc_srcs(t.srcs)
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

has_objc_srcs_test = unittest.make(_has_objc_srcs_test)

def objc_files_test_suite():
    return unittest.suite(
        "objc_files_tests",
        parse_for_import_test,
        collect_src_info_test,
        active_lines_test,
        target_defines_test,
        has_objc_srcs_test,
    )
