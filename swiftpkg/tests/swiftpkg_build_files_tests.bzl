"""Tests for `swiftpkg_bld_decls` module."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("@cgrindel_bazel_starlib//bzllib:defs.bzl", "bazel_labels", "lists")
load(
    "//config_settings/spm/configuration:configurations.bzl",
    spm_configurations = "configurations",
)
load(
    "//config_settings/spm/platform:platforms.bzl",
    spm_platforms = "platforms",
)
load("//swiftpkg/internal:artifact_infos.bzl", "artifact_infos", "link_types")
load("//swiftpkg/internal:header_symlinks.bzl", "header_symlinks")
load("//swiftpkg/internal:pkg_ctxs.bzl", "pkg_ctxs")
load("//swiftpkg/internal:pkginfo_targets.bzl", "pkginfo_targets")
load(
    "//swiftpkg/internal:pkginfos.bzl",
    "build_setting_kinds",
    "library_type_kinds",
    "pkginfos",
)
load("//swiftpkg/internal:starlark_codegen.bzl", scg = "starlark_codegen")
load(
    "//swiftpkg/internal:swiftpkg_build_files.bzl",
    "swiftpkg_build_files",
)
load(":testutils.bzl", "testutils")

# MARK: - Test Data

_repo_name = "@swiftpkg_mypackage"

def _pkg_info(
        expose_build_targets = False,
        extra_targets = [],
        platforms = []):
    return pkginfos.new(
        name = "MyPackage",
        path = "/path/to/my-package",
        tools_version = "5.9",
        url = "https://github.com/my/package",
        version = "0.4.2",
        dependencies = [
            pkginfos.new_dependency(
                identity = "swift-argument-parser",
                name = "SwiftArgumentParser",
                source_control = pkginfos.new_source_control(
                    pin = pkginfos.new_pin(
                        identity = "swift-argument-parser",
                        kind = "remoteSourceControl",
                        location = "https://github.com/apple/swift-argument-parser",
                        state = pkginfos.new_pin_state(
                            revision = "6c89474e62719ddcc1e9614989fff2f68208fe10",
                            version = "1.0.0",
                        ),
                    ),
                ),
            ),
        ],
        platforms = platforms,
        products = [
            pkginfos.new_product(
                name = "oldstyleexec",
                type = pkginfos.new_product_type(executable = True),
                targets = ["RegularTargetForExec"],
            ),
            pkginfos.new_product(
                name = "RegularSwiftTargetAsLibrary",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["RegularSwiftTargetAsLibrary"],
            ),
            pkginfos.new_product(
                name = "LibraryWithBinaryTargets",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["LibraryWithBinaryTargets"],
            ),
            pkginfos.new_product(
                name = "SharedBinaryProduct",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["SharedBinaryLibA", "SharedBinaryLibB"],
            ),
            pkginfos.new_product(
                name = "LibraryWithBinaryInTargets",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["LibraryWithBinaryInTargets", "BinaryFrameworkTarget"],
            ),
            pkginfos.new_product(
                name = "ConditionalBinaryDedupProduct",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["ConditionalBinaryDepsA", "ConditionalBinaryDepsB"],
            ),
            pkginfos.new_product(
                name = "ObjcLibraryWithModulemap",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["ObjcLibraryWithModulemap"],
            ),
            pkginfos.new_product(
                name = "swiftexec",
                type = pkginfos.new_product_type(executable = True),
                targets = ["SwiftExecutableTarget"],
            ),
            pkginfos.new_product(
                name = "SystemLibraryTarget",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["SystemLibraryTarget"],
            ),
            pkginfos.new_product(
                name = "BinaryFrameworkTarget",
                type = pkginfos.new_product_type(
                    library = pkginfos.new_library_type(
                        library_type_kinds.automatic,
                    ),
                ),
                targets = ["BinaryFrameworkTarget"],
            ),
        ],
        targets = [
            # Old-style regular library that is used to create a binary from an
            # executable product.
            pkginfos.new_target(
                name = "RegularTargetForExec",
                type = "regular",
                c99name = "RegularTargetForExec",
                module_type = "SwiftTarget",
                path = "Source/RegularTargetForExec",
                sources = [
                    "main.swift",
                ],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "RegularSwiftTargetAsLibrary",
                        ),
                    ),
                ],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "RegularSwiftTargetAsLibrary",
                type = "regular",
                c99name = "RegularSwiftTargetAsLibrary",
                module_type = "SwiftTarget",
                path = "Source/RegularSwiftTargetAsLibrary",
                sources = [
                    "RegularSwiftTargetAsLibrary.swift",
                ],
                dependencies = [],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "RegularSwiftTargetAsLibraryTests",
                type = "test",
                c99name = "RegularSwiftTargetAsLibraryTests",
                module_type = "SwiftTarget",
                path = "Tests/RegularSwiftTargetAsLibraryTests",
                sources = [
                    "RegularSwiftTargetAsLibraryTests.swift",
                ],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "RegularSwiftTargetAsLibrary",
                        ),
                    ),
                ],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "SwiftExecutableTarget",
                type = "executable",
                c99name = "SwiftExecutableTarget",
                module_type = "SwiftTarget",
                path = "Source/SwiftExecutableTarget",
                sources = ["main.swift"],
                dependencies = [],
                swift_settings = pkginfos.new_swift_settings([
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.define,
                        values = ["FOOBAR"],
                        condition = pkginfos.new_build_setting_condition(
                            platforms = [
                                spm_platforms.ios,
                                spm_platforms.tvos,
                            ],
                        ),
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.language_modes,
                        values = ["6"],
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.experimental_features,
                        values = ["BuiltinModule"],
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.upcoming_features,
                        values = ["ExistentialAny"],
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.unsafe_flags,
                        values = ["-cross-module-optimization"],
                        condition = pkginfos.new_build_setting_condition(
                            configuration = spm_configurations.release,
                        ),
                    ),
                ]),
                clang_settings = pkginfos.new_clang_settings([
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.define,
                        values = ["_GNU_SOURCE", "GREETING=hello world"],
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.define,
                        values = ["_WASI_EMULATED_MMAN"],
                        condition = pkginfos.new_build_setting_condition(
                            platforms = [spm_platforms.wasi],
                        ),
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.define,
                        values = ["DEBUG_LOGGING"],
                        condition = pkginfos.new_build_setting_condition(
                            configuration = spm_configurations.debug,
                        ),
                    ),
                ]),
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "ClangLibrary",
                type = "regular",
                c99name = "ClangLibrary",
                module_type = "ClangTarget",
                path = ".",
                # NOTE: SPM does not report header files in the sources for clang
                # targets. The `swift_package` code reads the filesystem to find
                # the sources.
                sources = [
                    "src/foo.cc",
                ],
                source_paths = [
                    "src/",
                ],
                exclude_paths = [
                    "src/do_not_include_me.cc",
                ],
                public_hdrs_path = "include",
                dependencies = [],
                clang_settings = pkginfos.new_clang_settings([
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.define,
                        values = ["PLATFORM_POSIX=1"],
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.header_search_path,
                        values = ["./"],
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.unsafe_flags,
                        values = ["-danger"],
                        condition = pkginfos.new_build_setting_condition(
                            configuration = spm_configurations.release,
                        ),
                    ),
                ]),
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = [
                        "src/foo.cc",
                        "src/foo.h",
                    ],
                    public_includes = ["include"],
                    private_includes = ["src"],
                    textual_hdrs = ["src/foo.cc"],
                ),
            ),
            pkginfos.new_target(
                name = "ObjcLibraryDep",
                type = "regular",
                c99name = "ObjcLibraryDep",
                module_type = "ClangTarget",
                path = ".",
                sources = [
                    "objc_dep/foo.m",
                    "objc_dep/foo.h",
                ],
                source_paths = [
                    "objc_dep/",
                ],
                public_hdrs_path = "include",
                dependencies = [],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = [
                        "src/foo.m",
                        "src/foo.h",
                    ],
                ),
                objc_src_info = pkginfos.new_objc_src_info(),
            ),
            pkginfos.new_target(
                name = "ObjcLibrary",
                type = "regular",
                c99name = "ObjcLibrary",
                module_type = "ClangTarget",
                path = ".",
                # NOTE: SPM does not report header files in the sources for clang
                # targets. The `swift_package` code reads the filesystem to find
                # the sources.
                sources = [
                    "src/foo.m",
                    "src/foo.h",
                ],
                source_paths = [
                    "src/",
                ],
                public_hdrs_path = "include",
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference("ObjcLibraryDep"),
                    ),
                ],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = [
                        "src/foo.h",
                        "src/foo.m",
                    ],
                    public_includes = ["include"],
                    private_includes = ["src"],
                    textual_hdrs = ["src/foo.m"],
                ),
                objc_src_info = pkginfos.new_objc_src_info(
                    builtin_frameworks = [
                        "Foundation",
                        "UIKit",
                    ],
                ),
            ),
            pkginfos.new_target(
                name = "ObjcLibraryWithModulemap",
                type = "regular",
                c99name = "ObjcLibraryWithModulemap",
                module_type = "ClangTarget",
                path = ".",
                # NOTE: SPM does not report header files in the sources for clang
                # targets. The `swift_package` code reads the filesystem to find
                # the sources.
                sources = [
                    "src/foo.m",
                    "src/foo.h",
                ],
                source_paths = [
                    "src/",
                ],
                public_hdrs_path = "include",
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference("ObjcLibraryDep"),
                    ),
                ],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = [
                        "src/foo.h",
                        "src/foo.m",
                    ],
                    public_includes = ["include"],
                    private_includes = ["src"],
                    textual_hdrs = ["src/foo.m"],
                    modulemap_path = "include/module.modulemap",
                ),
                objc_src_info = pkginfos.new_objc_src_info(
                    builtin_frameworks = [
                        "Foundation",
                        "UIKit",
                    ],
                ),
            ),
            pkginfos.new_target(
                name = "SwiftLibraryWithConditionalDep",
                type = "regular",
                c99name = "SwiftLibraryWithConditionalDep",
                module_type = "SwiftTarget",
                path = "Source/SwiftLibraryWithConditionalDep",
                sources = [
                    "SwiftLibraryWithConditionalDep.swift",
                ],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference("ClangLibrary"),
                    ),
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "RegularSwiftTargetAsLibrary",
                            condition = pkginfos.new_target_dependency_condition(
                                platforms = ["ios", "tvos"],
                            ),
                        ),
                    ),
                ],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "LibraryWithBinaryTargets",
                type = "regular",
                c99name = "LibraryWithBinaryTargets",
                module_type = "SwiftTarget",
                path = "Source/LibraryWithBinaryTargets",
                sources = ["LibraryWithBinaryTargets.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "BinaryFrameworkTarget",
                        ),
                    ),
                    pkginfos.new_target_dependency(
                        target = pkginfos.new_target_reference(
                            "ConditionalBinaryFrameworkTarget",
                            condition = pkginfos.new_target_dependency_condition(
                                platforms = [
                                    spm_platforms.ios,
                                    spm_platforms.maccatalyst,
                                    spm_platforms.macos,
                                    spm_platforms.tvos,
                                ],
                            ),
                        ),
                    ),
                ],
                product_memberships = ["LibraryWithBinaryTargets"],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "SharedBinaryLibA",
                type = "regular",
                c99name = "SharedBinaryLibA",
                module_type = "SwiftTarget",
                path = "Source/SharedBinaryLibA",
                sources = ["SharedBinaryLibA.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "BinaryFrameworkTarget",
                        ),
                    ),
                ],
                product_memberships = ["SharedBinaryProduct"],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "SharedBinaryLibB",
                type = "regular",
                c99name = "SharedBinaryLibB",
                module_type = "SwiftTarget",
                path = "Source/SharedBinaryLibB",
                sources = ["SharedBinaryLibB.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "BinaryFrameworkTarget",
                        ),
                    ),
                ],
                product_memberships = ["SharedBinaryProduct"],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "LibraryWithBinaryInTargets",
                type = "regular",
                c99name = "LibraryWithBinaryInTargets",
                module_type = "SwiftTarget",
                path = "Source/LibraryWithBinaryInTargets",
                sources = ["LibraryWithBinaryInTargets.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "BinaryFrameworkTarget",
                        ),
                    ),
                ],
                product_memberships = ["LibraryWithBinaryInTargets"],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "ConditionalBinaryDepsA",
                type = "regular",
                c99name = "ConditionalBinaryDepsA",
                module_type = "SwiftTarget",
                path = "Source/ConditionalBinaryDepsA",
                sources = ["ConditionalBinaryDepsA.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "BinaryFrameworkTarget",
                            condition = pkginfos.new_target_dependency_condition(
                                platforms = [spm_platforms.ios],
                            ),
                        ),
                    ),
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "ConditionalBinaryFrameworkTarget",
                            condition = pkginfos.new_target_dependency_condition(
                                platforms = [spm_platforms.ios],
                            ),
                        ),
                    ),
                ],
                product_memberships = ["ConditionalBinaryDedupProduct"],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "ConditionalBinaryDepsB",
                type = "regular",
                c99name = "ConditionalBinaryDepsB",
                module_type = "SwiftTarget",
                path = "Source/ConditionalBinaryDepsB",
                sources = ["ConditionalBinaryDepsB.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "BinaryFrameworkTarget",
                            condition = pkginfos.new_target_dependency_condition(
                                platforms = [spm_platforms.ios],
                            ),
                        ),
                    ),
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "ConditionalBinaryFrameworkTarget",
                        ),
                    ),
                ],
                product_memberships = ["ConditionalBinaryDedupProduct"],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "ClangLibraryWithConditionalDep",
                type = "regular",
                c99name = "ClangLibraryWithConditionalDep",
                module_type = "ClangTarget",
                path = ".",
                # NOTE: SPM does not report header files in the sources for clang
                # targets. The `swift_package` code reads the filesystem to find
                # the sources.
                sources = [
                    "src/foo.cc",
                ],
                source_paths = [
                    "src/",
                ],
                public_hdrs_path = "include",
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference(
                            "ClangLibrary",
                            condition = pkginfos.new_target_dependency_condition(
                                platforms = ["ios", "tvos"],
                            ),
                        ),
                    ),
                ],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = [
                        "src/foo.cc",
                        "src/foo.h",
                    ],
                    public_includes = ["include"],
                    private_includes = ["src"],
                    textual_hdrs = ["src/foo.cc"],
                ),
            ),
            pkginfos.new_target(
                name = "SwiftForObjcTarget",
                type = "regular",
                c99name = "SwiftForObjcTarget",
                module_type = "SwiftTarget",
                path = "Source/SwiftForObjcTarget",
                sources = [
                    "SwiftForObjcTarget.swift",
                ],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference("ObjcLibraryDep"),
                    ),
                ],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(has_objc_directive = True),
            ),
            pkginfos.new_target(
                name = "SwiftLibraryWithFilePathResource",
                type = "regular",
                c99name = "SwiftLibraryWithFilePathResource",
                module_type = "SwiftTarget",
                path = "Source/SwiftLibraryWithFilePathResource",
                sources = [
                    "SwiftLibraryWithFilePathResource.swift",
                ],
                resources = [
                    pkginfos.new_resource(
                        path = "Source/SwiftLibraryWithFilePathResource/Resources/chicken.json",
                        rule = pkginfos.new_resource_rule(
                            process = pkginfos.new_resource_rule_process(),
                        ),
                    ),
                ],
                dependencies = [],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "SwiftLibraryWithPrecompiledBundleResource",
                type = "regular",
                c99name = "SwiftLibraryWithPrecompiledBundleResource",
                module_type = "SwiftTarget",
                path = "Source/SwiftLibraryWithPrecompiledBundleResource",
                sources = [
                    "SwiftLibraryWithPrecompiledBundleResource.swift",
                ],
                resources = [
                    pkginfos.new_resource(
                        path = "Source/SwiftLibraryWithPrecompiledBundleResource/Resources/PrecompiledResources.bundle",
                        rule = pkginfos.new_resource_rule(
                            process = pkginfos.new_resource_rule_process(),
                        ),
                    ),
                    pkginfos.new_resource(
                        path = "Source/SwiftLibraryWithPrecompiledBundleResource/Resources/chicken.json",
                        rule = pkginfos.new_resource_rule(
                            process = pkginfos.new_resource_rule_process(),
                        ),
                    ),
                ],
                dependencies = [],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "ClangLibraryWithResources",
                type = "regular",
                c99name = "ClangLibraryWithResources",
                module_type = "ClangTarget",
                path = ".",
                sources = [
                    "src/foo.c",
                ],
                source_paths = [
                    "src/",
                ],
                public_hdrs_path = "include",
                resources = [
                    pkginfos.new_resource(
                        path = "Source/ClangLibraryWithResources/PrivacyInfo.xcprivacy",
                        rule = pkginfos.new_resource_rule(
                            process = pkginfos.new_resource_rule_process(),
                        ),
                    ),
                ],
                dependencies = [],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = ["src/foo.c"],
                    public_includes = ["include"],
                ),
            ),
            pkginfos.new_target(
                name = "ObjcLibraryWithResources",
                type = "regular",
                c99name = "ObjcLibraryWithResources",
                module_type = "ClangTarget",
                path = ".",
                # NOTE: SPM does not report header files in the sources for clang
                # targets. The `swift_package` code reads the filesystem to find
                # the sources.
                sources = [
                    "src/foo.m",
                    "src/foo.h",
                ],
                source_paths = [
                    "src/",
                ],
                public_hdrs_path = "include",
                resources = [
                    pkginfos.new_resource(
                        path = "Source/ObjcLibraryWithResources/Resources/chicken.json",
                        rule = pkginfos.new_resource_rule(
                            process = pkginfos.new_resource_rule_process(),
                        ),
                    ),
                ],
                dependencies = [],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = [
                        "src/foo.h",
                        "src/foo.m",
                    ],
                    public_includes = ["include"],
                    private_includes = ["src"],
                    textual_hdrs = ["src/foo.m"],
                ),
                objc_src_info = pkginfos.new_objc_src_info(
                    builtin_frameworks = [
                        "Foundation",
                        "UIKit",
                    ],
                ),
            ),
            pkginfos.new_target(
                name = "ObjcxxLibraryWithResources",
                type = "regular",
                c99name = "ObjcxxLibraryWithResources",
                module_type = "ClangTarget",
                path = ".",
                sources = [
                    "src/foo.mm",
                    "src/foo.h",
                ],
                source_paths = [
                    "src/",
                ],
                public_hdrs_path = "include",
                resources = [
                    pkginfos.new_resource(
                        path = "Source/ObjcxxLibraryWithResources/Resources/data.json",
                        rule = pkginfos.new_resource_rule(
                            process = pkginfos.new_resource_rule_process(),
                        ),
                    ),
                ],
                dependencies = [],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["include/external.h"],
                    srcs = [
                        "src/foo.h",
                        "src/foo.mm",
                    ],
                    public_includes = ["include"],
                    private_includes = ["src"],
                    textual_hdrs = ["src/foo.mm"],
                ),
                objc_src_info = pkginfos.new_objc_src_info(
                    builtin_frameworks = [
                        "Foundation",
                    ],
                ),
            ),
            pkginfos.new_target(
                name = "SystemLibraryTarget",
                type = "system",
                c99name = "SystemLibraryTarget",
                module_type = "SystemLibraryTarget",
                path = "Sources/SystemLibraryTarget",
                sources = [],
                dependencies = [],
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = ["someHeader.h"],
                    modulemap_path = "module.modulemap",
                ),
            ),
            pkginfos.new_target(
                name = "BinaryFrameworkTarget",
                type = "binary",
                c99name = "BinaryFrameworkTarget",
                module_type = "BinaryTarget",
                path = "BinaryFrameworkTarget.xcframework",
                sources = [],
                dependencies = [],
                product_memberships = [
                    "BinaryFrameworkTarget",
                    "ConditionalBinaryDedupProduct",
                    "LibraryWithBinaryTargets",
                ],
                repo_name = _repo_name,
            ),
            pkginfos.new_target(
                name = "ConditionalBinaryFrameworkTarget",
                type = "binary",
                c99name = "ConditionalBinaryFrameworkTarget",
                module_type = "BinaryTarget",
                path = "ConditionalBinaryFrameworkTarget.xcframework",
                sources = [],
                dependencies = [],
                product_memberships = [
                    "ConditionalBinaryDedupProduct",
                    "LibraryWithBinaryTargets",
                ],
                repo_name = _repo_name,
            ),
            pkginfos.new_target(
                name = "SwiftLibraryWithImplicitXcprivacy",
                type = "regular",
                c99name = "SwiftLibraryWithImplicitXcprivacy",
                module_type = "SwiftTarget",
                path = "Source/SwiftLibraryWithImplicitXcprivacy",
                sources = ["SwiftLibraryWithImplicitXcprivacy.swift"],
                resources = [
                    pkginfos.new_resource(
                        path = "Source/SwiftLibraryWithImplicitXcprivacy/PrivacyInfo.xcprivacy",
                        rule = pkginfos.new_resource_rule(copy = True),
                    ),
                ],
                dependencies = [],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
                implicit_xcprivacy_resources_only = True,
            ),
        ] + extra_targets,
        expose_build_targets = expose_build_targets,
    )

def _pkg_info_with_traits():
    """Package info with enabled traits for testing trait -D flags."""
    return pkginfos.new(
        name = "TraitPackage",
        path = "/path/to/trait-package",
        tools_version = "6.1",
        url = "https://github.com/my/trait-package",
        version = "1.0.0",
        dependencies = [],
        products = [],
        targets = [
            pkginfos.new_target(
                name = "TraitLibrary",
                type = "regular",
                c99name = "TraitLibrary",
                module_type = "SwiftTarget",
                path = "Sources/TraitLibrary",
                sources = [
                    "TraitLibrary.swift",
                ],
                dependencies = [],
                swift_settings = pkginfos.new_swift_settings([
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.define,
                        values = ["UNCONDITIONAL_DEFINE"],
                    ),
                ]),
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "TraitClangLibrary",
                type = "regular",
                c99name = "TraitClangLibrary",
                module_type = "ClangTarget",
                path = "Sources/TraitClangLibrary",
                sources = [
                    "foo.c",
                ],
                dependencies = [],
                clang_settings = pkginfos.new_clang_settings([]),
                repo_name = _repo_name,
                clang_src_info = pkginfos.new_clang_src_info(
                    hdrs = [],
                    srcs = [
                        "foo.c",
                    ],
                    public_includes = [
                        "include",
                    ],
                ),
            ),
        ],
        enabled_traits = ["FeatureA", "FeatureB"],
    )

def _pkg_ctx(
        pkg_info,
        target_deps = {},
        module_aliases = {},
        dep_module_aliases = "",
        dep_minimum_os_versions = {},
        header_symlinks = []):
    return pkg_ctxs.new(
        pkg_info = pkg_info,
        repo_name = _repo_name,
        target_deps = target_deps,
        module_aliases = module_aliases,
        dep_module_aliases = dep_module_aliases,
        dep_minimum_os_versions = dep_minimum_os_versions,
        header_symlinks = header_symlinks,
    )

def _target_build_file(
        pkg_info,
        target_name,
        artifact_infos = [],
        target_deps = {},
        module_aliases = {},
        dep_module_aliases = "",
        dep_minimum_os_versions = {},
        header_symlinks = []):
    target = pkginfo_targets.get(pkg_info.targets, target_name)
    repository_ctx = testutils.new_stub_repository_ctx(
        repo_name = _repo_name[1:],
    )
    pkg_ctx = _pkg_ctx(
        pkg_info,
        target_deps = target_deps,
        module_aliases = module_aliases,
        dep_module_aliases = dep_module_aliases,
        dep_minimum_os_versions = dep_minimum_os_versions,
        header_symlinks = header_symlinks,
    )
    return swiftpkg_build_files.new_for_target(repository_ctx, pkg_ctx, target, artifact_infos = artifact_infos)

def _product_build_file(pkg_info, product_name, target_deps = {}, dep_minimum_os_versions = {}):
    product = lists.find(pkg_info.products, lambda p: p.name == product_name)
    return swiftpkg_build_files.new_for_product(
        pkg_ctx = _pkg_ctx(
            pkg_info,
            target_deps = target_deps,
            dep_minimum_os_versions = dep_minimum_os_versions,
        ),
        product = product,
    )

def _decl(build_file, name):
    for decl in build_file.decls:
        if decl.name == name:
            return decl
    fail("Declaration '{}' not found. Available declarations: [{}]".format(
        name,
        ", ".join([decl.name for decl in build_file.decls]),
    ))

def _assert_decl(env, build_file, name, kind):
    decl = _decl(build_file, name)
    asserts.equals(env, kind, decl.kind, name)
    return decl

def _assert_minimum_os_attrs(env, attrs, expected = {}):
    expected_attrs = {
        "ios_minimum_os": "12.0",
        "macos_minimum_os": "10.13",
        "tvos_minimum_os": "12.0",
        "visionos_minimum_os": "1.0",
        "watchos_minimum_os": "4.0",
    }
    expected_attrs.update(expected)
    for attr_name, expected_value in expected_attrs.items():
        asserts.equals(env, expected_value, attrs.get(attr_name), attr_name)

# MARK: - Tests

def _minimum_os_wrapper_behavior_test(ctx):
    env = unittest.begin(ctx)

    pkg_info = _pkg_info(
        platforms = [
            pkginfos.new_platform("ios", "13.0"),
        ],
    )

    swift_library_bf = _target_build_file(pkg_info, "RegularSwiftTargetAsLibrary")
    wrapper = _assert_decl(
        env,
        swift_library_bf,
        "RegularSwiftTargetAsLibrary.rspm",
        "spm_minimum_os_target",
    )
    asserts.equals(env, [":RegularSwiftTargetAsLibrary.rspm.__impl"], wrapper.attrs["deps"])
    asserts.false(env, "tags" in wrapper.attrs)
    _assert_minimum_os_attrs(env, wrapper.attrs, expected = {"ios_minimum_os": "13.0"})

    swift_library_impl = _assert_decl(
        env,
        swift_library_bf,
        "RegularSwiftTargetAsLibrary.rspm.__impl",
        "swift_library",
    )
    asserts.false(env, "minimum_os_version" in swift_library_impl.attrs)
    asserts.false(env, "ios_minimum_os" in swift_library_impl.attrs)
    asserts.equals(env, ["manual"], swift_library_impl.attrs["tags"])

    regular_exec_bf = _target_build_file(pkg_info, "RegularTargetForExec")
    regular_exec_impl = _assert_decl(
        env,
        regular_exec_bf,
        "RegularTargetForExec.rspm.__impl",
        "swift_library",
    )
    asserts.equals(
        env,
        "[\"@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm\"]",
        scg.to_starlark(regular_exec_impl.attrs["deps"]),
    )

    swift_test_bf = _target_build_file(pkg_info, "RegularSwiftTargetAsLibraryTests")
    _assert_decl(
        env,
        swift_test_bf,
        "RegularSwiftTargetAsLibraryTests.rspm",
        "spm_minimum_os_test",
    )
    _assert_decl(
        env,
        swift_test_bf,
        "RegularSwiftTargetAsLibraryTests.rspm.__impl",
        "swift_test",
    )

    swift_binary_bf = _target_build_file(pkg_info, "SwiftExecutableTarget")
    _assert_decl(
        env,
        swift_binary_bf,
        "SwiftExecutableTarget.rspm",
        "spm_minimum_os_binary",
    )
    swift_binary_impl = _assert_decl(
        env,
        swift_binary_bf,
        "SwiftExecutableTarget.rspm.__impl",
        "swift_binary",
    )
    asserts.false(env, "minimum_os_version" in swift_binary_impl.attrs)
    asserts.equals(env, ["manual"], swift_binary_impl.attrs["tags"])

    clang_bf = _target_build_file(pkg_info, "ClangLibrary")
    _assert_decl(env, clang_bf, "ClangLibrary.rspm", "spm_minimum_os_target")
    clang_impl = _assert_decl(env, clang_bf, "ClangLibrary.rspm.__impl", "cc_library")
    asserts.equals(env, ["manual"], clang_impl.attrs["tags"])

    objc_bf = _target_build_file(pkg_info, "ObjcLibrary")
    _assert_decl(env, objc_bf, "ObjcLibrary.rspm", "spm_minimum_os_target")
    objc_impl = _assert_decl(env, objc_bf, "ObjcLibrary.rspm.__impl", "objc_library")
    asserts.equals(env, ["manual"], objc_impl.attrs["tags"])
    objc_compile = _assert_decl(env, objc_bf, "ObjcLibrary.rspm_objc", "objc_library")
    asserts.equals(
        env,
        "[\"@swiftpkg_mypackage//:ObjcLibraryDep.rspm\"]",
        scg.to_starlark(objc_compile.attrs["deps"]),
    )

    resource_bf = _target_build_file(pkg_info, "SwiftLibraryWithFilePathResource")
    _assert_decl(
        env,
        resource_bf,
        "SwiftLibraryWithFilePathResource.rspm",
        "spm_minimum_os_target",
    )
    resource_impl = _assert_decl(
        env,
        resource_bf,
        "SwiftLibraryWithFilePathResource.rspm.__impl",
        "swift_library",
    )
    asserts.true(
        env,
        ":SwiftLibraryWithFilePathResource.rspm_resource_bundle_accessor" in resource_impl.attrs["srcs"],
    )
    asserts.false(env, "minimum_os_version" in resource_impl.attrs)

    xcprivacy_bf = _target_build_file(
        pkg_info,
        "SwiftLibraryWithImplicitXcprivacy",
    )
    _assert_decl(
        env,
        xcprivacy_bf,
        "SwiftLibraryWithImplicitXcprivacy.rspm.__impl",
        "swift_library",
    )
    _assert_decl(
        env,
        xcprivacy_bf,
        "SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle_accessor",
        "resource_bundle_accessor",
    )
    _assert_decl(
        env,
        xcprivacy_bf,
        "SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle",
        "apple_resource_bundle",
    )

    system_bf = _target_build_file(pkg_info, "SystemLibraryTarget")
    _assert_decl(env, system_bf, "SystemLibraryTarget.rspm", "spm_minimum_os_target")
    system_impl = _assert_decl(env, system_bf, "SystemLibraryTarget.rspm.__impl", "cc_library")
    asserts.equals(env, ["manual"], system_impl.attrs["tags"])

    binary_bf = _target_build_file(pkg_info, "BinaryFrameworkTarget", artifact_infos = [
        artifact_infos.new_xcframework_info(
            path = "BinaryFrameworkTarget.xcframework",
            framework_infos = [
                artifact_infos.new_framework_info(
                    path = "BinaryFrameworkTarget.xcframework/ios-arm64/BinaryFrameworkTarget.framework",
                    link_type = link_types.static,
                ),
            ],
        ),
    ])
    _assert_decl(env, binary_bf, "BinaryFrameworkTarget.rspm", "spm_minimum_os_target")
    binary_impl = _assert_decl(
        env,
        binary_bf,
        "BinaryFrameworkTarget.rspm.__impl",
        "apple_static_xcframework_import",
    )
    asserts.equals(env, ["manual"], binary_impl.attrs["tags"])

    oldstyle_product_bf = _product_build_file(pkg_info, "oldstyleexec")
    oldstyle_wrapper = _assert_decl(env, oldstyle_product_bf, "oldstyleexec", "spm_minimum_os_binary")
    asserts.equals(env, [":oldstyleexec.__impl"], oldstyle_wrapper.attrs["deps"])
    oldstyle_impl = _assert_decl(env, oldstyle_product_bf, "oldstyleexec.__impl", "swift_binary")
    asserts.equals(env, ["@swiftpkg_mypackage//:RegularTargetForExec.rspm"], oldstyle_impl.attrs["deps"])
    asserts.equals(env, ["manual"], oldstyle_impl.attrs["tags"])

    library_product_bf = _product_build_file(pkg_info, "RegularSwiftTargetAsLibrary")
    library_product = _assert_decl(
        env,
        library_product_bf,
        "RegularSwiftTargetAsLibrary",
        "swift_library_group",
    )
    asserts.equals(
        env,
        "[\"@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm\"]",
        scg.to_starlark(library_product.attrs["deps"]),
    )

    executable_product_bf = _product_build_file(pkg_info, "swiftexec")
    executable_product = _assert_decl(env, executable_product_bf, "swiftexec", "alias")
    asserts.equals(env, "@swiftpkg_mypackage//:SwiftExecutableTarget.rspm", executable_product.attrs["actual"])

    return unittest.end(env)

minimum_os_wrapper_behavior_test = unittest.make(_minimum_os_wrapper_behavior_test)

def _minimum_os_wrapper_raises_to_dependency_floors_test(ctx):
    env = unittest.begin(ctx)

    # The package declares iOS 13 / macOS 10.15. `UsesArgumentParser` imports
    # a product whose effective floors are iOS 15 / macOS 12 (as swift-parsing
    # imports swift-case-paths under Swift 6.4), and `WrapsArgumentParser`
    # depends on it in-package. Both are raised; unrelated targets are not.
    pkg_info = _pkg_info(
        platforms = [
            pkginfos.new_platform("ios", "13.0"),
            pkginfos.new_platform("macos", "10.15"),
        ],
        extra_targets = [
            pkginfos.new_target(
                name = "UsesArgumentParser",
                type = "regular",
                c99name = "UsesArgumentParser",
                module_type = "SwiftTarget",
                path = "Source/UsesArgumentParser",
                sources = ["UsesArgumentParser.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        product = pkginfos.new_product_reference(
                            "ArgumentParser",
                            "SwiftArgumentParser",
                        ),
                    ),
                ],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
            pkginfos.new_target(
                name = "WrapsArgumentParser",
                type = "regular",
                c99name = "WrapsArgumentParser",
                module_type = "SwiftTarget",
                path = "Source/WrapsArgumentParser",
                sources = ["WrapsArgumentParser.swift"],
                dependencies = [
                    pkginfos.new_target_dependency(
                        by_name = pkginfos.new_by_name_reference("UsesArgumentParser"),
                    ),
                ],
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
        ],
    )
    raised_versions = {
        "ios": "15.0",
        "macos": "12.0",
        "tvos": "12.0",
        "visionos": "1.0",
        "watchos": "4.0",
    }
    dep_minimum_os_versions = {
        "swift-argument-parser": {
            "package": raised_versions,
            "products": {"ArgumentParser": raised_versions},
        },
    }
    raised = {"ios_minimum_os": "15.0", "macos_minimum_os": "12.0"}
    declared = {"ios_minimum_os": "13.0", "macos_minimum_os": "10.15"}

    for target_name in ["UsesArgumentParser", "WrapsArgumentParser"]:
        bf = _target_build_file(
            pkg_info,
            target_name,
            dep_minimum_os_versions = dep_minimum_os_versions,
        )
        wrapper = _assert_decl(env, bf, target_name + ".rspm", "spm_minimum_os_target")
        _assert_minimum_os_attrs(env, wrapper.attrs, expected = raised)

    unrelated_bf = _target_build_file(
        pkg_info,
        "RegularSwiftTargetAsLibrary",
        dep_minimum_os_versions = dep_minimum_os_versions,
    )
    unrelated = _assert_decl(
        env,
        unrelated_bf,
        "RegularSwiftTargetAsLibrary.rspm",
        "spm_minimum_os_target",
    )
    _assert_minimum_os_attrs(env, unrelated.attrs, expected = declared)

    oldstyle_product_bf = _product_build_file(
        pkg_info,
        "oldstyleexec",
        dep_minimum_os_versions = dep_minimum_os_versions,
    )
    oldstyle_wrapper = _assert_decl(env, oldstyle_product_bf, "oldstyleexec", "spm_minimum_os_binary")
    _assert_minimum_os_attrs(env, oldstyle_wrapper.attrs, expected = declared)

    # A dependency with lower floors never lowers the declared versions.
    lower_bf = _target_build_file(
        pkg_info,
        "UsesArgumentParser",
        dep_minimum_os_versions = {
            "swift-argument-parser": {
                "package": {"ios": "12.0", "macos": "10.13"},
                "products": {"ArgumentParser": {"ios": "12.0", "macos": "10.13"}},
            },
        },
    )
    lower_wrapper = _assert_decl(env, lower_bf, "UsesArgumentParser.rspm", "spm_minimum_os_target")
    _assert_minimum_os_attrs(env, lower_wrapper.attrs, expected = declared)

    return unittest.end(env)

minimum_os_wrapper_raises_to_dependency_floors_test = unittest.make(_minimum_os_wrapper_raises_to_dependency_floors_test)

def _manual_target_deps_test(ctx):
    env = unittest.begin(ctx)

    pkg_info = _pkg_info(extra_targets = [
        pkginfos.new_target(
            name = "CrossPackageTarget",
            type = "regular",
            c99name = "CrossPackageTarget",
            module_type = "SwiftTarget",
            path = "SubPackage/CrossPackageTarget",
            sources = ["CrossPackageTarget.swift"],
            dependencies = [],
            label = bazel_labels.new(
                name = "CrossPackageTarget.rspm",
                package = "SubPackage",
                repository_name = _repo_name,
            ),
            swift_src_info = pkginfos.new_swift_src_info(),
        ),
    ])

    swift_bf = _target_build_file(
        pkg_info,
        "RegularTargetForExec",
        target_deps = {
            "RegularTargetForExec": [
                ":SameBuildFileDep",
                "SwiftExecutableTarget",
                ":SystemLibraryTarget",
                ":CrossPackageTarget",
                "SwiftExecutableTarget.rspm_custom",
                "@manual_deps//:SwiftDep",
            ],
            "RegularTargetForExec.rspm.__impl": ["@manual_deps//:ExactSwiftDep"],
        },
    )
    swift_impl = _assert_decl(
        env,
        swift_bf,
        "RegularTargetForExec.rspm.__impl",
        "swift_library",
    )
    asserts.equals(
        env,
        """\
[
    "@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm",
    ":SameBuildFileDep",
    ":SwiftExecutableTarget.rspm",
    ":SystemLibraryTarget.rspm",
    ":CrossPackageTarget",
    "SwiftExecutableTarget.rspm_custom",
    "@manual_deps//:SwiftDep",
    "@manual_deps//:ExactSwiftDep",
]""",
        scg.to_starlark(swift_impl.attrs["deps"]),
    )

    clang_bf = _target_build_file(
        pkg_info,
        "ClangLibrary",
        target_deps = {
            "ClangLibrary": ["@manual_deps//:ClangImplDep"],
            "ClangLibrary.rspm_cxx": ["@manual_deps//:ClangChildDep"],
        },
    )
    clang_impl = _assert_decl(env, clang_bf, "ClangLibrary.rspm.__impl", "cc_library")
    asserts.equals(
        env,
        """\
[
    ":ClangLibrary.rspm_modulemap",
    ":ClangLibrary.rspm_cxx",
    "@manual_deps//:ClangImplDep",
]""",
        scg.to_starlark(clang_impl.attrs["deps"]),
    )
    clang_child = _assert_decl(env, clang_bf, "ClangLibrary.rspm_cxx", "cc_library")
    asserts.equals(
        env,
        "[\"@manual_deps//:ClangChildDep\"]",
        scg.to_starlark(clang_child.attrs["deps"]),
    )

    product_bf = _product_build_file(
        pkg_info,
        "oldstyleexec",
        target_deps = {
            "oldstyleexec": ["@manual_deps//:ProductDep"],
        },
    )
    product_impl = _assert_decl(env, product_bf, "oldstyleexec.__impl", "swift_binary")
    asserts.equals(
        env,
        [
            "@swiftpkg_mypackage//:RegularTargetForExec.rspm",
            "@manual_deps//:ProductDep",
        ],
        product_impl.attrs["deps"],
    )

    return unittest.end(env)

manual_target_deps_test = unittest.make(_manual_target_deps_test)

def _target_generation_test(ctx):
    env = unittest.begin(ctx)

    tests = [
        struct(
            msg = "Swift library target",
            name = "RegularSwiftTargetAsLibrary",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "RegularSwiftTargetAsLibrary.rspm",
    deps = [":RegularSwiftTargetAsLibrary.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "RegularSwiftTargetAsLibrary.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    module_name = "RegularSwiftTargetAsLibrary",
    package_name = "MyPackage",
    srcs = ["Source/RegularSwiftTargetAsLibrary/RegularSwiftTargetAsLibrary.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift library target with package platforms",
            name = "RegularSwiftTargetAsLibrary",
            pkg_info = _pkg_info(
                platforms = [
                    pkginfos.new_platform("ios", "13.0"),
                    pkginfos.new_platform("macos", "10.15"),
                    pkginfos.new_platform("tvos", "13.0"),
                    pkginfos.new_platform("visionOS", "1.0"),
                    pkginfos.new_platform("watchos", "6.0"),
                ],
            ),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "RegularSwiftTargetAsLibrary.rspm",
    deps = [":RegularSwiftTargetAsLibrary.rspm.__impl"],
    ios_minimum_os = "13.0",
    macos_minimum_os = "10.15",
    tvos_minimum_os = "13.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "6.0",
)

swift_library(
    name = "RegularSwiftTargetAsLibrary.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    module_name = "RegularSwiftTargetAsLibrary",
    package_name = "MyPackage",
    srcs = ["Source/RegularSwiftTargetAsLibrary/RegularSwiftTargetAsLibrary.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        # The RegularTargetForExec target is an older style executable definition (regular).
        # We create the swift_library in the target package. Then, we create the
        # executable when defining the product.
        struct(
            msg = "Swift regular target associated with executable product",
            name = "RegularTargetForExec",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "RegularTargetForExec.rspm",
    deps = [":RegularTargetForExec.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "RegularTargetForExec.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    deps = ["@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm"],
    module_name = "RegularTargetForExec",
    package_name = "MyPackage",
    srcs = ["Source/RegularTargetForExec/main.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift test target",
            name = "RegularSwiftTargetAsLibraryTests",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_test")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_test")

spm_minimum_os_test(
    name = "RegularSwiftTargetAsLibraryTests.rspm",
    deps = [":RegularSwiftTargetAsLibraryTests.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_test(
    name = "RegularSwiftTargetAsLibraryTests.rspm.__impl",
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    deps = ["@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm"],
    module_name = "RegularSwiftTargetAsLibraryTests",
    package_name = "MyPackage",
    srcs = ["Tests/RegularSwiftTargetAsLibraryTests/RegularSwiftTargetAsLibraryTests.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift executable target",
            name = "SwiftExecutableTarget",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_binary")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_binary")

spm_minimum_os_binary(
    name = "SwiftExecutableTarget.rspm",
    deps = [":SwiftExecutableTarget.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_binary(
    name = "SwiftExecutableTarget.rspm.__impl",
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-D_GNU_SOURCE",
        "-Xcc",
        "-DGREETING=hello world",
    ] + select({
        "@rules_swift_package_manager//config_settings/spm/configuration:debug": [
            "-Xcc",
            "-DDEBUG_LOGGING",
        ],
        "//conditions:default": [],
    }) + select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": ["-DFOOBAR"],
        "//conditions:default": [],
    }) + select({
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": ["-DFOOBAR"],
        "//conditions:default": [],
    }) + select({
        "@rules_swift_package_manager//config_settings/spm/platform:wasi": [
            "-Xcc",
            "-D_WASI_EMULATED_MMAN",
        ],
        "//conditions:default": [],
    }) + select({
        "@rules_swift_package_manager//config_settings/spm/configuration:release": ["-cross-module-optimization"],
        "//conditions:default": [],
    }),
    features = [
        "swift.enable_v6",
        "swift.experimental.BuiltinModule",
        "swift.upcoming.ExistentialAny",
    ],
    module_name = "SwiftExecutableTarget",
    package_name = "MyPackage",
    srcs = ["Source/SwiftExecutableTarget/main.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "simple clang target",
            name = "ClangLibrary",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "generate_modulemap")

cc_library(
    name = "ClangLibrary.rspm.__impl",
    deps = [
        ":ClangLibrary.rspm_modulemap",
        ":ClangLibrary.rspm_cxx",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

cc_library(
    name = "ClangLibrary.rspm_cxx",
    alwayslink = True,
    aspect_hints = ["ClangLibrary.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ClangLibrary",
        "-DPLATFORM_POSIX=1",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage/src",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }) + select({
        "@rules_swift_package_manager//config_settings/spm/configuration:release": ["-danger"],
        "//conditions:default": [],
    }),
    hdrs = ["include/external.h"],
    includes = ["include"],
    srcs = [
        "src/foo.cc",
        "src/foo.h",
    ],
    textual_hdrs = ["src/foo.cc"],
    visibility = ["//:__subpackages__"],
)

generate_modulemap(
    name = "ClangLibrary.rspm_modulemap",
    deps = [],
    hdrs = ["include/external.h"],
    module_name = "ClangLibrary",
    visibility = ["//:__subpackages__"],
)

spm_minimum_os_target(
    name = "ClangLibrary.rspm",
    deps = [":ClangLibrary.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "ClangLibrary.rspm_swift_hint",
    module_map = "ClangLibrary.rspm_modulemap",
    module_name = "ClangLibrary",
)
""",
        ),
        struct(
            msg = "Objc target",
            name = "ObjcLibrary",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library", "objc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "generate_modulemap")

generate_modulemap(
    name = "ObjcLibrary.rspm_modulemap",
    deps = [],
    hdrs = ["include/external.h"],
    module_name = "ObjcLibrary",
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcLibrary.rspm.__impl",
    deps = [
        ":ObjcLibrary.rspm_modulemap",
        ":ObjcLibrary.rspm_objc",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcLibrary.rspm_objc",
    alwayslink = True,
    aspect_hints = ["ObjcLibrary.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ObjcLibrary",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage/src",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    deps = ["@swiftpkg_mypackage//:ObjcLibraryDep.rspm"],
    enable_modules = True,
    hdrs = ["include/external.h"],
    includes = ["include"],
    sdk_frameworks = select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": [
            "Foundation",
            "UIKit",
        ],
        "@rules_swift_package_manager//config_settings/spm/platform:macos": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": [
            "Foundation",
            "UIKit",
        ],
        "@rules_swift_package_manager//config_settings/spm/platform:watchos": [
            "Foundation",
            "UIKit",
        ],
        "//conditions:default": [],
    }),
    srcs = [
        "src/foo.m",
        "src/foo.h",
    ],
    textual_hdrs = ["src/foo.m"],
    visibility = ["//:__subpackages__"],
)

spm_minimum_os_target(
    name = "ObjcLibrary.rspm",
    deps = [":ObjcLibrary.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "ObjcLibrary.rspm_swift_hint",
    module_map = "ObjcLibrary.rspm_modulemap",
    module_name = "ObjcLibrary",
)
""",
        ),
        struct(
            msg = "Objc target with a modulemap",
            name = "ObjcLibraryWithModulemap",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library", "objc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

objc_library(
    name = "ObjcLibraryWithModulemap.rspm.__impl",
    deps = [":ObjcLibraryWithModulemap.rspm_objc"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcLibraryWithModulemap.rspm_objc",
    alwayslink = True,
    aspect_hints = ["ObjcLibraryWithModulemap.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ObjcLibraryWithModulemap",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage/src",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    deps = ["@swiftpkg_mypackage//:ObjcLibraryDep.rspm"],
    enable_modules = True,
    hdrs = [
        "include/external.h",
        "include/module.modulemap",
    ],
    includes = ["include"],
    sdk_frameworks = select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": [
            "Foundation",
            "UIKit",
        ],
        "@rules_swift_package_manager//config_settings/spm/platform:macos": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": [
            "Foundation",
            "UIKit",
        ],
        "@rules_swift_package_manager//config_settings/spm/platform:watchos": [
            "Foundation",
            "UIKit",
        ],
        "//conditions:default": [],
    }),
    srcs = [
        "src/foo.m",
        "src/foo.h",
    ],
    textual_hdrs = ["src/foo.m"],
    visibility = ["//:__subpackages__"],
)

spm_minimum_os_target(
    name = "ObjcLibraryWithModulemap.rspm",
    deps = [":ObjcLibraryWithModulemap.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "ObjcLibraryWithModulemap.rspm_swift_hint",
    module_map = "include/module.modulemap",
    module_name = "ObjcLibraryWithModulemap",
)
""",
        ),
        struct(
            msg = "Swift target with conditional dep",
            name = "SwiftLibraryWithConditionalDep",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "SwiftLibraryWithConditionalDep.rspm",
    deps = [":SwiftLibraryWithConditionalDep.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "SwiftLibraryWithConditionalDep.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    deps = ["@swiftpkg_mypackage//:ClangLibrary.rspm"] + select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": ["@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": ["@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm"],
        "//conditions:default": [],
    }),
    module_name = "SwiftLibraryWithConditionalDep",
    package_name = "MyPackage",
    srcs = ["Source/SwiftLibraryWithConditionalDep/SwiftLibraryWithConditionalDep.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Clang target with conditional dep",
            name = "ClangLibraryWithConditionalDep",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "generate_modulemap")

cc_library(
    name = "ClangLibraryWithConditionalDep.rspm.__impl",
    deps = [
        ":ClangLibraryWithConditionalDep.rspm_modulemap",
        ":ClangLibraryWithConditionalDep.rspm_cxx",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

cc_library(
    name = "ClangLibraryWithConditionalDep.rspm_cxx",
    alwayslink = True,
    aspect_hints = ["ClangLibraryWithConditionalDep.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ClangLibraryWithConditionalDep",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage/src",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    deps = select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": ["@swiftpkg_mypackage//:ClangLibrary.rspm"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": ["@swiftpkg_mypackage//:ClangLibrary.rspm"],
        "//conditions:default": [],
    }),
    hdrs = ["include/external.h"],
    includes = ["include"],
    srcs = [
        "src/foo.cc",
        "src/foo.h",
    ],
    textual_hdrs = ["src/foo.cc"],
    visibility = ["//:__subpackages__"],
)

generate_modulemap(
    name = "ClangLibraryWithConditionalDep.rspm_modulemap",
    deps = [],
    hdrs = ["include/external.h"],
    module_name = "ClangLibraryWithConditionalDep",
    visibility = ["//:__subpackages__"],
)

spm_minimum_os_target(
    name = "ClangLibraryWithConditionalDep.rspm",
    deps = [":ClangLibraryWithConditionalDep.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "ClangLibraryWithConditionalDep.rspm_swift_hint",
    module_map = "ClangLibraryWithConditionalDep.rspm_modulemap",
    module_name = "ClangLibraryWithConditionalDep",
)
""",
        ),
        struct(
            msg = "Swift library target with @objc directives and Objc dep",
            name = "SwiftForObjcTarget",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "SwiftForObjcTarget.rspm",
    deps = [":SwiftForObjcTarget.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "SwiftForObjcTarget.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    deps = ["@swiftpkg_mypackage//:ObjcLibraryDep.rspm"],
    features = ["swift.propagate_generated_module_map"],
    generates_header = True,
    module_name = "SwiftForObjcTarget",
    package_name = "MyPackage",
    srcs = ["Source/SwiftForObjcTarget/SwiftForObjcTarget.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift library target with file path resource",
            name = "SwiftLibraryWithFilePathResource",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "resource_bundle_accessor", "resource_bundle_infoplist")

apple_resource_bundle(
    name = "SwiftLibraryWithFilePathResource.rspm_resource_bundle",
    bundle_name = "MyPackage_SwiftLibraryWithFilePathResource",
    infoplists = [":SwiftLibraryWithFilePathResource.rspm_resource_bundle_infoplist"],
    resources = ["Source/SwiftLibraryWithFilePathResource/Resources/chicken.json"],
    visibility = ["//:__subpackages__"],
)

resource_bundle_accessor(
    name = "SwiftLibraryWithFilePathResource.rspm_resource_bundle_accessor",
    bundle_name = "MyPackage_SwiftLibraryWithFilePathResource",
)

resource_bundle_infoplist(
    name = "SwiftLibraryWithFilePathResource.rspm_resource_bundle_infoplist",
    region = "en",
)

spm_minimum_os_target(
    name = "SwiftLibraryWithFilePathResource.rspm",
    deps = [":SwiftLibraryWithFilePathResource.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "SwiftLibraryWithFilePathResource.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    data = select({
        "@apple_support//configs:apple": [":SwiftLibraryWithFilePathResource.rspm_resource_bundle"],
        "//conditions:default": [],
    }),
    module_name = "SwiftLibraryWithFilePathResource",
    package_name = "MyPackage",
    srcs = [
        "Source/SwiftLibraryWithFilePathResource/SwiftLibraryWithFilePathResource.swift",
        ":SwiftLibraryWithFilePathResource.rspm_resource_bundle_accessor",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "xcprivacy-only target: accessor gated on Apple",
            name = "SwiftLibraryWithImplicitXcprivacy",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "resource_bundle_accessor", "resource_bundle_infoplist")

apple_resource_bundle(
    name = "SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle",
    bundle_name = "MyPackage_SwiftLibraryWithImplicitXcprivacy",
    infoplists = [":SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle_infoplist"],
    resources = ["Source/SwiftLibraryWithImplicitXcprivacy/PrivacyInfo.xcprivacy"],
    visibility = ["//:__subpackages__"],
)

resource_bundle_accessor(
    name = "SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle_accessor",
    bundle_name = "MyPackage_SwiftLibraryWithImplicitXcprivacy",
)

resource_bundle_infoplist(
    name = "SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle_infoplist",
    region = "en",
)

spm_minimum_os_target(
    name = "SwiftLibraryWithImplicitXcprivacy.rspm",
    deps = [":SwiftLibraryWithImplicitXcprivacy.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "SwiftLibraryWithImplicitXcprivacy.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    data = select({
        "@apple_support//configs:apple": [":SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle"],
        "//conditions:default": [],
    }),
    module_name = "SwiftLibraryWithImplicitXcprivacy",
    package_name = "MyPackage",
    srcs = ["Source/SwiftLibraryWithImplicitXcprivacy/SwiftLibraryWithImplicitXcprivacy.swift"] + select({
        "@apple_support//configs:apple": [":SwiftLibraryWithImplicitXcprivacy.rspm_resource_bundle_accessor"],
        "//conditions:default": [],
    }),
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift library target with precompiled bundle resource.",
            name = "SwiftLibraryWithPrecompiledBundleResource",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_bundle_import", "apple_resource_bundle")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "resource_bundle_accessor", "resource_bundle_infoplist")

apple_bundle_import(
    name = "SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle_PrecompiledResources_bundle",
    bundle_imports = glob(["Source/SwiftLibraryWithPrecompiledBundleResource/Resources/PrecompiledResources.bundle/**/*"]),
)

apple_resource_bundle(
    name = "SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle",
    bundle_name = "MyPackage_SwiftLibraryWithPrecompiledBundleResource",
    infoplists = [":SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle_infoplist"],
    resources = [
        "Source/SwiftLibraryWithPrecompiledBundleResource/Resources/chicken.json",
        ":SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle_PrecompiledResources_bundle",
    ],
    visibility = ["//:__subpackages__"],
)

resource_bundle_accessor(
    name = "SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle_accessor",
    bundle_name = "MyPackage_SwiftLibraryWithPrecompiledBundleResource",
)

resource_bundle_infoplist(
    name = "SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle_infoplist",
    region = "en",
)

spm_minimum_os_target(
    name = "SwiftLibraryWithPrecompiledBundleResource.rspm",
    deps = [":SwiftLibraryWithPrecompiledBundleResource.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "SwiftLibraryWithPrecompiledBundleResource.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    data = select({
        "@apple_support//configs:apple": [":SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle"],
        "//conditions:default": [],
    }),
    module_name = "SwiftLibraryWithPrecompiledBundleResource",
    package_name = "MyPackage",
    srcs = [
        "Source/SwiftLibraryWithPrecompiledBundleResource/SwiftLibraryWithPrecompiledBundleResource.swift",
        ":SwiftLibraryWithPrecompiledBundleResource.rspm_resource_bundle_accessor",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Clang target with resources and no Objc sources",
            name = "ClangLibraryWithResources",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "generate_modulemap", "resource_bundle_infoplist")

apple_resource_bundle(
    name = "ClangLibraryWithResources.rspm_resource_bundle",
    bundle_name = "MyPackage_ClangLibraryWithResources",
    infoplists = [":ClangLibraryWithResources.rspm_resource_bundle_infoplist"],
    resources = ["Source/ClangLibraryWithResources/PrivacyInfo.xcprivacy"],
    visibility = ["//:__subpackages__"],
)

cc_library(
    name = "ClangLibraryWithResources.rspm.__impl",
    data = select({
        "@apple_support//configs:apple": [":ClangLibraryWithResources.rspm_resource_bundle"],
        "//conditions:default": [],
    }),
    deps = [
        ":ClangLibraryWithResources.rspm_modulemap",
        ":ClangLibraryWithResources.rspm_c",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

cc_library(
    name = "ClangLibraryWithResources.rspm_c",
    alwayslink = True,
    aspect_hints = ["ClangLibraryWithResources.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ClangLibraryWithResources",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    hdrs = ["include/external.h"],
    includes = ["include"],
    srcs = ["src/foo.c"],
    visibility = ["//:__subpackages__"],
)

generate_modulemap(
    name = "ClangLibraryWithResources.rspm_modulemap",
    deps = [],
    hdrs = ["include/external.h"],
    module_name = "ClangLibraryWithResources",
    visibility = ["//:__subpackages__"],
)

resource_bundle_infoplist(
    name = "ClangLibraryWithResources.rspm_resource_bundle_infoplist",
    region = "en",
)

spm_minimum_os_target(
    name = "ClangLibraryWithResources.rspm",
    deps = [":ClangLibraryWithResources.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "ClangLibraryWithResources.rspm_swift_hint",
    module_map = "ClangLibraryWithResources.rspm_modulemap",
    module_name = "ClangLibraryWithResources",
)
""",
        ),
        struct(
            msg = "Objc target with resources",
            name = "ObjcLibraryWithResources",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library", "objc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "generate_modulemap", "objc_resource_bundle_accessor_hdr", "objc_resource_bundle_accessor_impl", "resource_bundle_infoplist")

apple_resource_bundle(
    name = "ObjcLibraryWithResources.rspm_resource_bundle",
    bundle_name = "MyPackage_ObjcLibraryWithResources",
    infoplists = [":ObjcLibraryWithResources.rspm_resource_bundle_infoplist"],
    resources = ["Source/ObjcLibraryWithResources/Resources/chicken.json"],
    visibility = ["//:__subpackages__"],
)

generate_modulemap(
    name = "ObjcLibraryWithResources.rspm_modulemap",
    deps = [],
    hdrs = ["include/external.h"],
    module_name = "ObjcLibraryWithResources",
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcLibraryWithResources.rspm.__impl",
    data = select({
        "@apple_support//configs:apple": [":ObjcLibraryWithResources.rspm_resource_bundle"],
        "//conditions:default": [],
    }),
    deps = [
        ":ObjcLibraryWithResources.rspm_modulemap",
        ":ObjcLibraryWithResources.rspm_objc",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcLibraryWithResources.rspm_objc",
    alwayslink = True,
    aspect_hints = ["ObjcLibraryWithResources.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ObjcLibraryWithResources",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage/src",
        "-include$(location :ObjcLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr)",
        "-I$(BINDIR)/external/bzlmodmangled~swiftpkg_mypackage/ObjcLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    enable_modules = True,
    hdrs = ["include/external.h"],
    includes = ["include"],
    sdk_frameworks = select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": [
            "Foundation",
            "UIKit",
        ],
        "@rules_swift_package_manager//config_settings/spm/platform:macos": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": [
            "Foundation",
            "UIKit",
        ],
        "@rules_swift_package_manager//config_settings/spm/platform:watchos": [
            "Foundation",
            "UIKit",
        ],
        "//conditions:default": [],
    }),
    srcs = [
        "src/foo.m",
        "src/foo.h",
        ":ObjcLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
        ":ObjcLibraryWithResources.rspm_objc_resource_bundle_accessor_impl",
    ],
    textual_hdrs = ["src/foo.m"],
    visibility = ["//:__subpackages__"],
)

objc_resource_bundle_accessor_hdr(
    name = "ObjcLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
    module_name = "ObjcLibraryWithResources",
)

objc_resource_bundle_accessor_impl(
    name = "ObjcLibraryWithResources.rspm_objc_resource_bundle_accessor_impl",
    bundle_name = "MyPackage_ObjcLibraryWithResources",
    extension = "m",
    module_name = "ObjcLibraryWithResources",
)

resource_bundle_infoplist(
    name = "ObjcLibraryWithResources.rspm_resource_bundle_infoplist",
    region = "en",
)

spm_minimum_os_target(
    name = "ObjcLibraryWithResources.rspm",
    deps = [":ObjcLibraryWithResources.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "ObjcLibraryWithResources.rspm_swift_hint",
    module_map = "ObjcLibraryWithResources.rspm_modulemap",
    module_name = "ObjcLibraryWithResources",
)
""",
        ),
        struct(
            msg = "ObjC++ target with resources",
            name = "ObjcxxLibraryWithResources",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_apple//apple:resources.bzl", "apple_resource_bundle")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library", "objc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")
load("@rules_swift_package_manager//swiftpkg:build_defs.bzl", "generate_modulemap", "objc_resource_bundle_accessor_hdr", "objc_resource_bundle_accessor_impl", "resource_bundle_infoplist")

apple_resource_bundle(
    name = "ObjcxxLibraryWithResources.rspm_resource_bundle",
    bundle_name = "MyPackage_ObjcxxLibraryWithResources",
    infoplists = [":ObjcxxLibraryWithResources.rspm_resource_bundle_infoplist"],
    resources = ["Source/ObjcxxLibraryWithResources/Resources/data.json"],
    visibility = ["//:__subpackages__"],
)

generate_modulemap(
    name = "ObjcxxLibraryWithResources.rspm_modulemap",
    deps = [],
    hdrs = ["include/external.h"],
    module_name = "ObjcxxLibraryWithResources",
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcxxLibraryWithResources.rspm.__impl",
    data = select({
        "@apple_support//configs:apple": [":ObjcxxLibraryWithResources.rspm_resource_bundle"],
        "//conditions:default": [],
    }),
    deps = [
        ":ObjcxxLibraryWithResources.rspm_modulemap",
        ":ObjcxxLibraryWithResources.rspm_objc",
        ":ObjcxxLibraryWithResources.rspm_objcxx",
    ],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcxxLibraryWithResources.rspm_objc",
    alwayslink = True,
    aspect_hints = ["ObjcxxLibraryWithResources.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ObjcxxLibraryWithResources",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage/src",
        "-include$(location :ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr)",
        "-I$(BINDIR)/external/bzlmodmangled~swiftpkg_mypackage/ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    enable_modules = True,
    hdrs = ["include/external.h"],
    includes = ["include"],
    sdk_frameworks = select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:macos": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:watchos": ["Foundation"],
        "//conditions:default": [],
    }),
    srcs = [
        "src/foo.h",
        ":ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
        ":ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_impl",
    ],
    textual_hdrs = ["src/foo.mm"],
    visibility = ["//:__subpackages__"],
)

objc_library(
    name = "ObjcxxLibraryWithResources.rspm_objcxx",
    alwayslink = True,
    aspect_hints = ["ObjcxxLibraryWithResources.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=ObjcxxLibraryWithResources",
        "-Iexternal/bzlmodmangled~swiftpkg_mypackage/src",
        "-include$(location :ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr)",
        "-I$(BINDIR)/external/bzlmodmangled~swiftpkg_mypackage/ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    enable_modules = True,
    hdrs = ["include/external.h"],
    includes = ["include"],
    sdk_frameworks = select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:macos": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": ["Foundation"],
        "@rules_swift_package_manager//config_settings/spm/platform:watchos": ["Foundation"],
        "//conditions:default": [],
    }),
    srcs = [
        "src/foo.mm",
        "src/foo.h",
        ":ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
    ],
    textual_hdrs = ["src/foo.mm"],
    visibility = ["//:__subpackages__"],
)

objc_resource_bundle_accessor_hdr(
    name = "ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_hdr",
    module_name = "ObjcxxLibraryWithResources",
)

objc_resource_bundle_accessor_impl(
    name = "ObjcxxLibraryWithResources.rspm_objc_resource_bundle_accessor_impl",
    bundle_name = "MyPackage_ObjcxxLibraryWithResources",
    extension = "m",
    module_name = "ObjcxxLibraryWithResources",
)

resource_bundle_infoplist(
    name = "ObjcxxLibraryWithResources.rspm_resource_bundle_infoplist",
    region = "en",
)

spm_minimum_os_target(
    name = "ObjcxxLibraryWithResources.rspm",
    deps = [":ObjcxxLibraryWithResources.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "ObjcxxLibraryWithResources.rspm_swift_hint",
    module_map = "ObjcxxLibraryWithResources.rspm_modulemap",
    module_name = "ObjcxxLibraryWithResources",
)
""",
        ),
        struct(
            msg = "System library target",
            name = "SystemLibraryTarget",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

swift_interop_hint(
    name = "SystemLibraryTarget.rspm_swift_hint",
    module_map = "module.modulemap",
    module_name = "SystemLibraryTarget",
)

cc_library(
    name = "SystemLibraryTarget.rspm.__impl",
    aspect_hints = [":SystemLibraryTarget.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
    ],
    hdrs = ["someHeader.h"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

spm_minimum_os_target(
    name = "SystemLibraryTarget.rspm",
    deps = [":SystemLibraryTarget.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)
""",
        ),
        struct(
            msg = "Swift library target with default visibility",
            name = "RegularSwiftTargetAsLibrary",
            pkg_info = _pkg_info(
                expose_build_targets = False,
            ),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "RegularSwiftTargetAsLibrary.rspm",
    deps = [":RegularSwiftTargetAsLibrary.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "RegularSwiftTargetAsLibrary.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    module_name = "RegularSwiftTargetAsLibrary",
    package_name = "MyPackage",
    srcs = ["Source/RegularSwiftTargetAsLibrary/RegularSwiftTargetAsLibrary.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift library target with public visibility",
            name = "RegularSwiftTargetAsLibrary",
            pkg_info = _pkg_info(
                expose_build_targets = True,
            ),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "RegularSwiftTargetAsLibrary.rspm",
    deps = [":RegularSwiftTargetAsLibrary.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//visibility:public"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "RegularSwiftTargetAsLibrary.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ],
    module_name = "RegularSwiftTargetAsLibrary",
    package_name = "MyPackage",
    srcs = ["Source/RegularSwiftTargetAsLibrary/RegularSwiftTargetAsLibrary.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift library target with enabled traits",
            name = "TraitLibrary",
            pkg_info = _pkg_info_with_traits(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

spm_minimum_os_target(
    name = "TraitLibrary.rspm",
    deps = [":TraitLibrary.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_library(
    name = "TraitLibrary.rspm.__impl",
    always_include_developer_search_paths = True,
    alwayslink = True,
    copts = [
        "-DSWIFT_PACKAGE",
        "-Xcc",
        "-DSWIFT_PACKAGE",
        "-DFeatureA",
        "-Xcc",
        "-DFeatureA",
        "-DFeatureB",
        "-Xcc",
        "-DFeatureB",
        "-DUNCONDITIONAL_DEFINE",
    ],
    module_name = "TraitLibrary",
    package_name = "TraitPackage",
    srcs = ["Sources/TraitLibrary/TraitLibrary.swift"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Clang library target with enabled traits",
            name = "TraitClangLibrary",
            pkg_info = _pkg_info_with_traits(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_interop_hint")
load("@rules_cc//cc:defs.bzl", "cc_library")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_target")

cc_library(
    name = "TraitClangLibrary.rspm.__impl",
    deps = [":TraitClangLibrary.rspm_c"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)

cc_library(
    name = "TraitClangLibrary.rspm_c",
    alwayslink = True,
    aspect_hints = ["TraitClangLibrary.rspm_swift_hint"],
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
        "-fmodule-name=TraitClangLibrary",
        "-DFeatureA",
        "-DFeatureB",
    ] + select({
        "@rules_swift_package_manager//config_settings/bazel/compilation_mode:dbg": ["-DDEBUG=1"],
        "//conditions:default": [],
    }),
    includes = ["include"],
    srcs = ["foo.c"],
    visibility = ["//:__subpackages__"],
)

spm_minimum_os_target(
    name = "TraitClangLibrary.rspm",
    deps = [":TraitClangLibrary.rspm.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//:__subpackages__"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_interop_hint(
    name = "TraitClangLibrary.rspm_swift_hint",
    module_map = None,
    module_name = "TraitClangLibrary",
)
""",
        ),
    ]
    for t in tests:
        target = pkginfo_targets.get(t.pkg_info.targets, t.name)
        repository_ctx = testutils.new_stub_repository_ctx(
            repo_name = _repo_name[1:],
            file_contents = {
                paths.normalize(paths.join(t.pkg_info.path, target.path, fname)): cnts
                for fname, cnts in getattr(t, "file_contents", {}).items()
            },
            find_results = {
                paths.normalize(paths.join(t.pkg_info.path, dirname)): [
                    paths.normalize(paths.join(t.pkg_info.path, dirname, fp))
                    for fp in file_paths
                ]
                for dirname, file_paths in getattr(t, "find_results", {}).items()
            },
            is_directory_results = {
                paths.normalize(paths.join(target.path, path)): result
                for path, result in getattr(t, "is_directory", {}).items()
            },
        )
        actual = scg.to_starlark(
            swiftpkg_build_files.new_for_target(repository_ctx, _pkg_ctx(t.pkg_info), target),
        )
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

target_generation_test = unittest.make(_target_generation_test)

def _product_generation_test(ctx):
    env = unittest.begin(ctx)

    tests = [
        struct(
            msg = "executable product referencing a regular target (old-style)",
            name = "oldstyleexec",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_binary")
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl", "spm_minimum_os_binary")

spm_minimum_os_binary(
    name = "oldstyleexec",
    deps = [":oldstyleexec.__impl"],
    ios_minimum_os = "12.0",
    macos_minimum_os = "10.13",
    tvos_minimum_os = "12.0",
    visibility = ["//visibility:public"],
    visionos_minimum_os = "1.0",
    watchos_minimum_os = "4.0",
)

swift_binary(
    name = "oldstyleexec.__impl",
    deps = ["@swiftpkg_mypackage//:RegularTargetForExec.rspm"],
    tags = ["manual"],
    visibility = ["//:__subpackages__"],
)
""",
        ),
        struct(
            msg = "Swift library product",
            name = "RegularSwiftTargetAsLibrary",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library_group")

swift_library_group(
    name = "RegularSwiftTargetAsLibrary",
    deps = ["@swiftpkg_mypackage//:RegularSwiftTargetAsLibrary.rspm"],
    visibility = ["//visibility:public"],
)
""",
        ),
        struct(
            msg = "library product with binary target dependencies",
            name = "LibraryWithBinaryTargets",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library_group")

swift_library_group(
    name = "LibraryWithBinaryTargets",
    deps = [
        "@swiftpkg_mypackage//:LibraryWithBinaryTargets.rspm",
        "@swiftpkg_mypackage//:BinaryFrameworkTarget.rspm",
    ] + select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": ["@swiftpkg_mypackage//:ConditionalBinaryFrameworkTarget.rspm"],
        "@rules_swift_package_manager//config_settings/spm/platform:macos": ["@swiftpkg_mypackage//:ConditionalBinaryFrameworkTarget.rspm"],
        "@rules_swift_package_manager//config_settings/spm/platform:tvos": ["@swiftpkg_mypackage//:ConditionalBinaryFrameworkTarget.rspm"],
        "//conditions:default": [],
    }),
    visibility = ["//visibility:public"],
)
""",
        ),
        struct(
            msg = "library product where two targets share a binary target dep",
            name = "SharedBinaryProduct",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library_group")

swift_library_group(
    name = "SharedBinaryProduct",
    deps = [
        "@swiftpkg_mypackage//:SharedBinaryLibA.rspm",
        "@swiftpkg_mypackage//:SharedBinaryLibB.rspm",
        "@swiftpkg_mypackage//:BinaryFrameworkTarget.rspm",
    ],
    visibility = ["//visibility:public"],
)
""",
        ),
        struct(
            msg = "library product listing a binary target in its targets",
            name = "LibraryWithBinaryInTargets",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library_group")

swift_library_group(
    name = "LibraryWithBinaryInTargets",
    deps = [
        "@swiftpkg_mypackage//:LibraryWithBinaryInTargets.rspm",
        "@swiftpkg_mypackage//:BinaryFrameworkTarget.rspm",
    ],
    visibility = ["//visibility:public"],
)
""",
        ),
        struct(
            msg = "conditional binary target dependencies are deduplicated",
            name = "ConditionalBinaryDedupProduct",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library_group")

swift_library_group(
    name = "ConditionalBinaryDedupProduct",
    deps = [
        "@swiftpkg_mypackage//:ConditionalBinaryDepsA.rspm",
        "@swiftpkg_mypackage//:ConditionalBinaryDepsB.rspm",
        "@swiftpkg_mypackage//:ConditionalBinaryFrameworkTarget.rspm",
    ] + select({
        "@rules_swift_package_manager//config_settings/spm/platform:ios": ["@swiftpkg_mypackage//:BinaryFrameworkTarget.rspm"],
        "//conditions:default": [],
    }),
    visibility = ["//visibility:public"],
)
""",
        ),
        struct(
            msg = "ObjC library with modulemap product",
            name = "ObjcLibraryWithModulemap",
            pkg_info = _pkg_info(),
            exp = """\
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library_group")

swift_library_group(
    name = "ObjcLibraryWithModulemap",
    deps = ["@swiftpkg_mypackage//:ObjcLibraryWithModulemap.rspm"],
    visibility = ["//visibility:public"],
)
""",
        ),
        struct(
            msg = "Swift exectable product",
            name = "swiftexec",
            pkg_info = _pkg_info(),
            exp = """\

alias(
    name = "swiftexec",
    actual = "@swiftpkg_mypackage//:SwiftExecutableTarget.rspm",
    visibility = ["//visibility:public"],
)
""",
        ),
    ]
    for t in tests:
        product = lists.find(t.pkg_info.products, lambda p: p.name == t.name)
        actual = scg.to_starlark(
            swiftpkg_build_files.new_for_product(
                pkg_ctx = _pkg_ctx(t.pkg_info),
                product = product,
            ),
        )
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

product_generation_test = unittest.make(_product_generation_test)

def _license_generation_test(ctx):
    env = unittest.begin(ctx)

    tests = [
        struct(
            msg = "No license",
            license = None,
            pkg_info = _pkg_info(),
            exp = """\
load("@rules_license//rules:package_info.bzl", "package_info")

package(
    default_package_metadata = [":package_info.rspm"],
)

package_info(
    name = "package_info.rspm",
    package_name = "MyPackage",
    package_url = "https://github.com/my/package",
    package_version = "0.4.2",
)
""",
        ),
        struct(
            msg = "Markdown license",
            license = "LICENSE.md",
            pkg_info = _pkg_info(),
            exp = """\
load("@rules_license//rules:package_info.bzl", "package_info")
load("@rules_license//rules:license.bzl", "license")

package(
    default_package_metadata = [
        ":license.rspm",
        ":package_info.rspm",
    ],
)

package_info(
    name = "package_info.rspm",
    package_name = "MyPackage",
    package_url = "https://github.com/my/package",
    package_version = "0.4.2",
)

license(
    name = "license.rspm",
    license_text = "LICENSE.md",
)
""",
        ),
        struct(
            msg = "License",
            license = "LICENSE",
            pkg_info = _pkg_info(),
            exp = """\
load("@rules_license//rules:package_info.bzl", "package_info")
load("@rules_license//rules:license.bzl", "license")

package(
    default_package_metadata = [
        ":license.rspm",
        ":package_info.rspm",
    ],
)

package_info(
    name = "package_info.rspm",
    package_name = "MyPackage",
    package_url = "https://github.com/my/package",
    package_version = "0.4.2",
)

license(
    name = "license.rspm",
    license_text = "LICENSE",
)
""",
        ),
    ]
    for t in tests:
        actual = scg.to_starlark(
            swiftpkg_build_files.new_for_license(
                pkg_info = t.pkg_info,
                license = t.license,
            ),
        )
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

license_generation_test = unittest.make(_license_generation_test)

def _module_aliases_test(ctx):
    env = unittest.begin(ctx)

    pkg_info = _pkg_info()

    # Own alias: the package renames its own module. The target is compiled
    # with the renamed `module_name` and a matching `-module-alias` flag, so
    # sources can keep self-qualifying with the original module name.
    own_bf = _target_build_file(
        pkg_info,
        "RegularSwiftTargetAsLibrary",
        module_aliases = {"RegularSwiftTargetAsLibrary": "RenamedLib"},
    )
    own_impl = _assert_decl(
        env,
        own_bf,
        "RegularSwiftTargetAsLibrary.rspm.__impl",
        "swift_library",
    )
    own_copts = scg.to_starlark(own_impl.attrs["copts"])
    asserts.equals(env, "RenamedLib", own_impl.attrs["module_name"])
    asserts.true(env, "-module-alias" in own_copts)
    asserts.true(env, "RegularSwiftTargetAsLibrary=RenamedLib" in own_copts)

    # Propagated alias: a direct dependency (swift-argument-parser) renames a
    # module. The dependent package keeps its own `module_name` but is still
    # compiled with the dependency's `-module-alias` flag, so its sources can
    # import the original module name.
    dep_bf = _target_build_file(
        pkg_info,
        "RegularSwiftTargetAsLibrary",
        dep_module_aliases = json.encode(
            {"swift-argument-parser": {"ArgumentParser": "SwiftArgParser"}},
        ),
    )
    dep_impl = _assert_decl(
        env,
        dep_bf,
        "RegularSwiftTargetAsLibrary.rspm.__impl",
        "swift_library",
    )
    dep_copts = scg.to_starlark(dep_impl.attrs["copts"])
    asserts.equals(env, "RegularSwiftTargetAsLibrary", dep_impl.attrs["module_name"])
    asserts.true(env, "-module-alias" in dep_copts)
    asserts.true(env, "ArgumentParser=SwiftArgParser" in dep_copts)

    # No aliases: no `-module-alias` flags are emitted and the module keeps its
    # original name.
    plain_bf = _target_build_file(pkg_info, "RegularSwiftTargetAsLibrary")
    plain_impl = _assert_decl(
        env,
        plain_bf,
        "RegularSwiftTargetAsLibrary.rspm.__impl",
        "swift_library",
    )
    plain_copts = scg.to_starlark(plain_impl.attrs["copts"])
    asserts.equals(env, "RegularSwiftTargetAsLibrary", plain_impl.attrs["module_name"])
    asserts.false(env, "-module-alias" in plain_copts)

    return unittest.end(env)

module_aliases_test = unittest.make(_module_aliases_test)

def _inference_settings_preserve_generation_test(ctx):
    env = unittest.begin(ctx)
    pkg_info = _pkg_info()
    target = pkginfo_targets.get(pkg_info.targets, "RegularSwiftTargetAsLibrary")
    repository_ctx = testutils.new_stub_repository_ctx(repo_name = _repo_name[1:])
    baseline = swiftpkg_build_files.new_for_target(repository_ctx, _pkg_ctx(pkg_info), target)
    for sdk, binary in [(False, False), (True, False), (False, True), (True, True)]:
        pkg_ctx = pkg_ctxs.new(
            pkg_info = pkg_info,
            repo_name = _repo_name,
            system_sdk_deps = sdk,
            binary_target_deps = binary,
        )
        asserts.equals(env, sdk, pkg_ctx.system_sdk_deps)
        asserts.equals(env, binary, pkg_ctx.binary_target_deps)
        actual = swiftpkg_build_files.new_for_target(repository_ctx, pkg_ctx, target)
        asserts.equals(env, baseline, actual)
    return unittest.end(env)

inference_settings_preserve_generation_test = unittest.make(_inference_settings_preserve_generation_test)

def _header_symlinks_test(ctx):
    env = unittest.begin(ctx)

    pkg_info = _pkg_info()
    links = [
        header_symlinks.new_link("src/Private/X.h", "src/X.h"),
        header_symlinks.new_link("include/Pub.h", "src/Pub.h"),
    ]

    objc_bf = _target_build_file(pkg_info, "ObjcLibrary", header_symlinks = links)
    objc_compile = _assert_decl(env, objc_bf, "ObjcLibrary.rspm_objc", "objc_library")
    asserts.true(
        env,
        ":src/Private/X.h.rspm_symlink" in objc_compile.attrs["srcs"],
        "private header symlink in srcs",
    )
    asserts.equals(
        env,
        ["include/external.h", ":include/Pub.h.rspm_symlink"],
        objc_compile.attrs["hdrs"],
    )
    asserts.equals(env, ["include", "src/Private"], objc_compile.attrs["includes"])

    # The symlinks' targets travel with the target as textual headers, after
    # the existing ones and without duplicates.
    asserts.equals(
        env,
        ["src/foo.m", "src/Pub.h", "src/X.h"],
        objc_compile.attrs["textual_hdrs"],
    )
    links_with_existing_target = links + [
        header_symlinks.new_link("src/Other/X.h", "src/X.h"),
        header_symlinks.new_link("src/Other/Foo.m.h", "src/foo.m"),
    ]
    objc_bf = _target_build_file(pkg_info, "ObjcLibrary", header_symlinks = links_with_existing_target)
    objc_compile = _assert_decl(env, objc_bf, "ObjcLibrary.rspm_objc", "objc_library")
    asserts.equals(
        env,
        ["src/foo.m", "src/Pub.h", "src/X.h"],
        objc_compile.attrs["textual_hdrs"],
    )

    # Without header symlinks, the target is unchanged.
    objc_bf = _target_build_file(pkg_info, "ObjcLibrary")
    objc_compile = _assert_decl(env, objc_bf, "ObjcLibrary.rspm_objc", "objc_library")
    asserts.equals(env, ["include"], objc_compile.attrs["includes"])
    asserts.equals(env, ["src/foo.m"], objc_compile.attrs["textual_hdrs"])
    asserts.equals(env, ["include/external.h"], objc_compile.attrs["hdrs"])

    asserts.equals(
        env,
        None,
        swiftpkg_build_files.new_for_header_symlinks(_pkg_ctx(pkg_info)),
    )
    symlinks_bf = swiftpkg_build_files.new_for_header_symlinks(
        _pkg_ctx(pkg_info, header_symlinks = links),
    )
    asserts.equals(
        env,
        ["include/Pub.h.rspm_symlink", "src/Private/X.h.rspm_symlink"],
        [decl.name for decl in symlinks_bf.decls],
    )
    decl = _assert_decl(env, symlinks_bf, "src/Private/X.h.rspm_symlink", "symlinked_header")
    asserts.equals(env, "src/Private/X.h", decl.attrs["out"])
    asserts.equals(env, ":src/X.h", decl.attrs["target"])

    return unittest.end(env)

header_symlinks_test = unittest.make(_header_symlinks_test)

def _swift_target_linker_settings_test(ctx):
    env = unittest.begin(ctx)
    pkg_info = pkginfos.new(
        name = "LinkerPackage",
        path = "/path/to/linker-package",
        tools_version = "5.9",
        url = "https://github.com/my/linker-package",
        version = "1.0.0",
        targets = [
            pkginfos.new_target(
                name = "SwiftLinkerTarget",
                type = "regular",
                c99name = "SwiftLinkerTarget",
                module_type = "SwiftTarget",
                path = "Sources/SwiftLinkerTarget",
                sources = ["SwiftLinkerTarget.swift"],
                dependencies = [],
                linker_settings = pkginfos.new_linker_settings([
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.linked_library,
                        values = ["z"],
                    ),
                    pkginfos.new_build_setting(
                        kind = build_setting_kinds.linked_framework,
                        values = ["MetalKit"],
                    ),
                ]),
                repo_name = _repo_name,
                swift_src_info = pkginfos.new_swift_src_info(),
            ),
        ],
    )
    build_file = _target_build_file(pkg_info, "SwiftLinkerTarget")
    decl = _assert_decl(env, build_file, "SwiftLinkerTarget.rspm.__impl", "swift_library")

    # `swift_library.linkopts` is not tokenized, so the framework reaches ld as one argument.
    asserts.equals(
        env,
        """\
[
    "-lz",
    "-Wl,-framework,MetalKit",
]""",
        scg.to_starlark(decl.attrs["linkopts"]),
    )
    return unittest.end(env)

swift_target_linker_settings_test = unittest.make(_swift_target_linker_settings_test)

def swiftpkg_build_files_test_suite():
    return unittest.suite(
        "swiftpkg_build_files_tests",
        header_symlinks_test,
        inference_settings_preserve_generation_test,
        minimum_os_wrapper_behavior_test,
        minimum_os_wrapper_raises_to_dependency_floors_test,
        manual_target_deps_test,
        target_generation_test,
        product_generation_test,
        license_generation_test,
        module_aliases_test,
        swift_target_linker_settings_test,
    )
