"""Fixtures for minimum OS transition tests."""

load("@build_bazel_rules_apple//apple:providers.bzl", "AppleDynamicFrameworkInfo", "apple_provider")
load("@build_bazel_rules_swift//swift:providers.bzl", "SwiftInfo")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")

def _swift_c_provider_target_impl(ctx):
    default_file = ctx.actions.declare_file("{}.txt".format(ctx.attr.name))
    output_group_file = ctx.actions.declare_file("{}.output-group.txt".format(ctx.attr.name))

    ctx.actions.write(
        output = default_file,
        content = ctx.label.name,
    )
    ctx.actions.write(
        output = output_group_file,
        content = ctx.label.name,
    )

    return [
        DefaultInfo(files = depset([default_file])),
        CcInfo(
            compilation_context = cc_common.create_compilation_context(),
            linking_context = cc_common.create_linking_context(
                linker_inputs = depset(),
            ),
        ),
        SwiftInfo(
            modules = [],
        ),
        OutputGroupInfo(
            spm_minimum_os_fixture = depset([output_group_file]),
        ),
    ]

swift_c_provider_target = rule(
    implementation = _swift_c_provider_target_impl,
)

def _executable_provider_target_impl(ctx):
    executable_file = ctx.actions.declare_file(ctx.attr.name)
    default_file = ctx.actions.declare_file("{}.default-file.txt".format(ctx.attr.name))
    default_runfile = ctx.actions.declare_file("{}.default-runfile.txt".format(ctx.attr.name))
    data_runfile = ctx.actions.declare_file("{}.data-runfile.txt".format(ctx.attr.name))

    ctx.actions.write(
        output = executable_file,
        content = "#!/bin/sh\n",
        is_executable = True,
    )
    ctx.actions.write(
        output = default_file,
        content = ctx.label.name,
    )
    ctx.actions.write(
        output = default_runfile,
        content = ctx.label.name,
    )
    ctx.actions.write(
        output = data_runfile,
        content = ctx.label.name,
    )

    return [
        DefaultInfo(
            executable = executable_file,
            files = depset([default_file]),
            default_runfiles = ctx.runfiles(files = [default_runfile]),
            data_runfiles = ctx.runfiles(files = [data_runfile]),
        ),
        RunEnvironmentInfo(
            environment = {"SPM_WRAPPER_FIXTURE": "1"},
        ),
        SwiftInfo(
            modules = [],
        ),
        testing.ExecutionInfo(
            requirements = {"requires-darwin": ""},
        ),
    ]

executable_provider_target = rule(
    implementation = _executable_provider_target_impl,
    executable = True,
)

def _spm_provider_consumer_impl(ctx):
    return [ctx.attr.dep[DefaultInfo]]

spm_provider_consumer = rule(
    implementation = _spm_provider_consumer_impl,
    attrs = {
        "dep": attr.label(
            mandatory = True,
            providers = [[CcInfo, SwiftInfo]],
        ),
    },
)

def _apple_framework_import_provider_target_impl(_ctx):
    cc_info = CcInfo(
        compilation_context = cc_common.create_compilation_context(),
        linking_context = cc_common.create_linking_context(
            linker_inputs = depset(),
        ),
    )
    return [
        DefaultInfo(),
        cc_info,
        AppleDynamicFrameworkInfo(cc_info = cc_info),
        apple_provider.merge_apple_framework_import_info([]),
    ]

apple_framework_import_provider_target = rule(
    implementation = _apple_framework_import_provider_target_impl,
)

def _minimum_os_probe_impl(ctx):
    # Record the minimum OS this target was configured with in the name of its
    # output so analysis tests can observe the configuration applied by the
    # wrapper transition. The transition always sets `--minimum_os_version` to
    # the active platform's package minimum (see #2300).
    minimum_os = ctx.fragments.cpp.minimum_os_version()
    probe_file = ctx.actions.declare_file("{}.min-os-{}.txt".format(
        ctx.attr.name,
        minimum_os,
    ))
    ctx.actions.write(output = probe_file, content = str(minimum_os))

    return [
        DefaultInfo(
            files = depset(
                [probe_file],
                transitive = [dep[DefaultInfo].files for dep in ctx.attr.deps],
            ),
        ),
        SwiftInfo(modules = []),
    ]

minimum_os_probe = rule(
    implementation = _minimum_os_probe_impl,
    attrs = {
        "deps": attr.label_list(
            doc = "Wrapped package targets imported by this target.",
        ),
    },
    fragments = ["cpp"],
    doc = "Emits a file named after the minimum OS it is configured with.",
)

def _root_minimum_os_transition_impl(_settings, attr):
    return {
        "//command_line_option:macos_minimum_os": attr.macos_minimum_os,
        "//command_line_option:minimum_os_version": attr.macos_minimum_os,
    }

_root_minimum_os_transition = transition(
    implementation = _root_minimum_os_transition_impl,
    inputs = [],
    outputs = [
        "//command_line_option:macos_minimum_os",
        "//command_line_option:minimum_os_version",
    ],
)

minimum_os_root = rule(
    implementation = _minimum_os_probe_impl,
    cfg = _root_minimum_os_transition,
    attrs = {
        "deps": attr.label_list(
            doc = "Wrapped package targets imported by this target.",
        ),
        "macos_minimum_os": attr.string(
            doc = ("The macOS minimum this target is built for, like a root " +
                   "at its own minimum."),
            mandatory = True,
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
    fragments = ["cpp"],
    doc = """\
A `minimum_os_probe` built for its own macOS minimum, as a target that isn't \
a package (e.g. a root `swift_library`) is.\
""",
)

def _stub_toolchain_impl(_ctx):
    return [platform_common.ToolchainInfo()]

stub_toolchain = rule(
    implementation = _stub_toolchain_impl,
    doc = """\
Satisfies toolchain resolution for a platform the tests never build for.\
""",
)
