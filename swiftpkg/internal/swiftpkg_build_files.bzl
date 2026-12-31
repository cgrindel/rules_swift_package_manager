"""Module for creating Bazel declarations to build a Swift package."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//lib:sets.bzl", "sets")
load("@cgrindel_bazel_starlib//bzllib:defs.bzl", "bazel_labels", "lists")
load(
    "//config_settings/bazel/compilation_mode:compilation_modes.bzl",
    bazel_compilation_modes = "compilation_modes",
)
load(":artifact_infos.bzl", "artifact_types", "link_types")
load(":bazel_apple_platforms.bzl", "bazel_apple_platforms")
load(":build_decls.bzl", "build_decls")
load(":build_files.bzl", "build_files")
load(":bzl_selects.bzl", "bzl_selects")
load(":header_symlinks.bzl", "header_symlinks")
load(":load_statements.bzl", "load_statements")
load(":manual_target_deps.bzl", "manual_target_deps")
load(":minimum_os_versions.bzl", "minimum_os_versions")
load(":pkginfo_target_deps.bzl", "pkginfo_target_deps")
load(":pkginfo_targets.bzl", "pkginfo_targets")
load(":pkginfos.bzl", "build_setting_kinds", "module_types", "pkginfos", "target_types")
load(":semver.bzl", "semver")
load(":starlark_codegen.bzl", scg = "starlark_codegen")

# MARK: - Target Entry Point

def _new_for_target(repository_ctx, pkg_ctx, target, artifact_infos = []):
    if target.module_type == module_types.clang:
        return _clang_target_build_file(repository_ctx, pkg_ctx, target)
    elif target.module_type == module_types.swift:
        return _swift_target_build_file(repository_ctx, pkg_ctx, target)
    elif target.module_type == module_types.system_library:
        return _system_library_build_file(repository_ctx, pkg_ctx, target)
    elif target.module_type == module_types.binary:
        # GH558: Support artifactBundle.
        xcf_artifact_info = lists.find(
            artifact_infos,
            lambda ai: ai.artifact_type == artifact_types.xcframework,
        )
        if xcf_artifact_info != None:
            return _xcframework_import_build_file(pkg_ctx, target, xcf_artifact_info)

    # GH046: Support plugins.
    return None

# MARK: - Header Symlinks

def _new_for_header_symlinks(pkg_ctx):
    """Create the targets that recreate the removed header symlinks.

    Args:
        pkg_ctx: A `struct` as returned by `pkg_ctxs.new`.

    Returns:
        A `struct` as returned by `build_files.new`, or `None`.
    """
    if not pkg_ctx.header_symlinks:
        return None
    decls = [
        build_decls.new(
            kind = swiftpkg_kinds.symlinked_header,
            name = header_symlinks.label_name(link),
            attrs = {
                "out": link.path,
                "target": ":{}".format(link.target),
                "visibility": _implementation_target_visibility(),
            },
        )
        for link in sorted(pkg_ctx.header_symlinks, key = lambda l: l.path)
    ]
    return build_files.new(
        load_stmts = [swiftpkg_symlinked_header_load_stmt],
        decls = decls,
    )

# MARK: - Swift Target

def _swift_target_build_file(repository_ctx, pkg_ctx, target):
    if target.swift_src_info == None:
        fail("Expected a `swift_src_info`. name: ", target.name)

    all_build_files = []
    public_label_name = pkginfo_targets.bazel_label_name(target)
    implementation_label_name = pkginfo_targets.implementation_label_name(public_label_name)

    # A module is renamed only when this package provides the aliased
    # product (SE-0339); a same-named module in another package is
    # unaffected.
    module_aliases = getattr(pkg_ctx, "module_aliases", {})
    module_name = module_aliases.get(target.c99name, target.c99name)
    attrs = {
        "module_name": module_name,
        "srcs": pkginfo_targets.srcs(target),
        "visibility": _implementation_target_visibility(),
    }

    def _update_attr_list(name, value):
        # We need to create a new list, because the retrieved list could be
        # frozen.
        attr_list = list(attrs.get(name, []))
        attr_list.append(value)
        attrs[name] = attr_list

    # Naively parse the tools semver.
    tools_version = pkg_ctx.pkg_info.tools_version or "0.0.0"
    tools_version_major, tools_version_minor = semver.major_minor(tools_version)

    # Gate package_name behind swift tools version 5.9
    if tools_version_major >= 6 or (tools_version_major == 5 and tools_version_minor >= 9):
        attrs["package_name"] = pkg_ctx.pkg_info.name

    target_deps = []
    macro_targets = []
    for target_dep in target.dependencies:
        dep_target_name = None
        if target_dep.target:
            dep_target_name = target_dep.target.target_name
        elif target_dep.by_name:
            dep_target_name = target_dep.by_name.name
        if not dep_target_name:
            target_deps.append(target_dep)
            continue
        dep_target = pkginfo_targets.get(
            targets = pkg_ctx.pkg_info.targets,
            name = dep_target_name,
            fail_if_not_found = False,
        )

        if not dep_target or dep_target.type != target_types.macro:
            target_deps.append(target_dep)
            continue
        macro_targets.append(dep_target)

    if macro_targets:
        attrs["plugins"] = [
            # The targets will be local to this repo. We do not want the '@'
            # prefix that can be added during normalization.
            bazel_labels.normalize(t.label).removeprefix("@")
            for t in macro_targets
        ]
    deps = []
    if target_deps:
        deps = lists.flatten([
            pkginfo_target_deps.bzl_select_list(pkg_ctx, td)
            for td in target_deps
        ])
    deps.extend(manual_target_deps.deps_for_target(pkg_ctx, target))
    if deps:
        attrs["deps"] = bzl_selects.to_starlark(deps)

    # NOTE: We specify defines using copts so that they stay local to the
    # target. Specifying them using the defines attribute will propagate them.
    copts = [
        # SPM directive instructing the code to build as if a Swift package.
        # https://github.com/apple/swift-package-manager/blob/main/Documentation/Usage.md#packaging-legacy-code
        "-DSWIFT_PACKAGE",
        # SPM directive instructing the code to build as if a Swift package for any clang modules.
        "-Xcc",
        "-DSWIFT_PACKAGE",
    ]

    # SPM automatically passes each enabled trait name as a -D flag (SE-0450).
    for trait_name in pkg_ctx.pkg_info.enabled_traits:
        copts.append("-D" + trait_name)
        copts.append("-Xcc")
        copts.append("-D" + trait_name)

    # Alias renamed modules so package sources can keep importing the
    # original module name. The flags cover modules renamed by this package
    # and by its direct dependencies; the package that renames a module gets
    # the alias too, because sources commonly self-qualify with their own
    # module name (e.g. swift-log's `Logging.Logger`).
    for original_name, renamed in getattr(pkg_ctx, "module_alias_flags", {}).items():
        copts.append("-module-alias")
        copts.append("{}={}".format(original_name, renamed))

    # GH046: Support plugins.

    is_library_target = lists.contains([target_types.library, target_types.regular], target.type)

    # Check if any of the sources indicate that the module will be used by
    # Objective-C code. If so, generate the bridge header file.
    features = []
    has_explicit_laguage_mode = False
    if target.swift_src_info.has_objc_directive and is_library_target:
        attrs["generates_header"] = True
        feature = bzl_selects.new(value = "swift.propagate_generated_module_map")
        features.append(feature)

    def _set_swift_version_selects(version, kind = None, condition = None):
        # rules_swift uses a feature for v6 and depends on that for other logic
        if version == "6":
            features.append(bzl_selects.new(
                value = "swift.enable_v6",
                kind = kind,
                condition = condition,
            ))
            return

        copts.append(bzl_selects.new(
            value = "-swift-version",
            kind = kind,
            condition = condition,
        ))
        copts.append(bzl_selects.new(
            value = version,
            kind = kind,
            condition = condition,
        ))

    if target.swift_settings != None:
        if len(target.swift_settings.defines) > 0:
            copts.extend(lists.flatten([
                bzl_selects.new_from_build_setting(
                    bs,
                    values_map_fn = lambda v: "-D" + v,
                )
                for bs in target.swift_settings.defines
            ]))
        if len(target.swift_settings.unsafe_flags) > 0:
            copts.extend(lists.flatten([
                bzl_selects.new_from_build_setting(bs)
                for bs in target.swift_settings.unsafe_flags
            ]))
        for bs in target.swift_settings.language_modes:
            has_explicit_laguage_mode = True
            for language_mode in lists.flatten(bzl_selects.new_from_build_setting(bs)):
                _set_swift_version_selects(
                    language_mode.value,
                    kind = language_mode.kind,
                    condition = language_mode.condition,
                )
        for bs in target.swift_settings.experimental_features:
            for experimental_feature in lists.flatten(bzl_selects.new_from_build_setting(bs)):
                new_experimental_feature = bzl_selects.new(
                    value = "swift.experimental." + experimental_feature.value,
                    kind = experimental_feature.kind,
                    condition = experimental_feature.condition,
                )
                features.append(new_experimental_feature)
        for bs in target.swift_settings.upcoming_features:
            for upcoming_feature in lists.flatten(bzl_selects.new_from_build_setting(bs)):
                new_upcoming_feature = bzl_selects.new(
                    value = "swift.upcoming." + upcoming_feature.value,
                    kind = upcoming_feature.kind,
                    condition = upcoming_feature.condition,
                )
                features.append(new_upcoming_feature)

    # SwiftPM passes a Swift target's cSettings defines to the Clang importer.
    if target.clang_settings != None:
        copts.extend(lists.flatten([
            bzl_selects.new_from_build_setting(
                pkginfos.new_build_setting(
                    kind = bs.kind,
                    values = lists.flatten([
                        ["-Xcc", "-D" + v]
                        for v in bs.values
                    ]),
                    condition = bs.condition,
                ),
            )
            for bs in target.clang_settings.defines
        ]))

    # If the target doesn't have a language mode use the package language mode.
    if not has_explicit_laguage_mode and pkg_ctx.pkg_info.language_mode:
        _set_swift_version_selects(pkg_ctx.pkg_info.language_mode)

    if len(features) > 0:
        attrs["features"] = bzl_selects.to_starlark(features, mutually_inclusive = True)
    if len(copts) > 0:
        attrs["copts"] = bzl_selects.to_starlark(copts, mutually_inclusive = True)

    linkopts = []
    if target.linker_settings != None:
        linkopts.extend(lists.flatten([
            bzl_selects.new_from_build_setting(bs)
            for bs in target.linker_settings.linked_libraries
        ]))

        # A Swift target's `.linkedFramework` settings were parsed and then dropped here, while
        # the Clang path emitted them, so a binary SDK's frameworks reached no consumer's link line.
        linkopts.extend(lists.flatten([
            bzl_selects.new_from_build_setting(bs)
            for bs in target.linker_settings.linked_frameworks
        ]))
    if linkopts:
        # Bazel tokenizes `cc_library.linkopts` but not `swift_library.linkopts`, so the clang
        # spelling `-framework Foo` arrives as one argument and clang rejects it. Hand the pair
        # to ld instead.
        attrs["linkopts"] = bzl_selects.to_starlark(
            linkopts,
            kind_handlers = {
                _condition_kinds.linked_library: bzl_selects.new_kind_handler(
                    transform = lambda ll: "-l{}".format(ll),
                ),
                _condition_kinds.linked_framework: bzl_selects.new_kind_handler(
                    transform = lambda f: "-Wl,-framework,{}".format(f),
                ),
            },
        )

    if target.resources:
        swift_apple_res_bundle_info = _apple_resource_bundle_for_swift(
            pkg_ctx,
            target,
        )
        all_build_files.append(swift_apple_res_bundle_info.build_file)
        attrs["data"] = _apple_resource_bundle_data(
            swift_apple_res_bundle_info.bundle_label_name,
        )
        accessor = ":{}".format(swift_apple_res_bundle_info.accessor_label_name)
        if target.implicit_xcprivacy_resources_only:
            # The bundle exists only on Apple, so its accessor must too.
            attrs["srcs"] = bzl_selects.to_starlark(
                list(attrs.get("srcs", [])) + [
                    bzl_selects.new(
                        value = accessor,
                        condition = "@apple_support//configs:apple",
                    ),
                ],
            )
        else:
            _update_attr_list("srcs", accessor)

    if is_library_target:
        load_stmts = [swift_library_load_stmt, spm_minimum_os_target_load_stmt]
        decls = [
            _minimum_os_wrapper_decl(
                pkg_ctx = pkg_ctx,
                target = target,
                kind = swiftpkg_minimum_os_kinds.target,
                name = public_label_name,
                actual = ":{}".format(implementation_label_name),
                visibility = _target_visibility(pkg_ctx.pkg_info.expose_build_targets),
            ),
            _swift_library_from_target(
                implementation_label_name,
                attrs,
            ),
        ]
    elif target.type == target_types.executable:
        load_stmts = [swift_binary_load_stmt, spm_minimum_os_binary_load_stmt]
        decls = [
            _minimum_os_wrapper_decl(
                pkg_ctx = pkg_ctx,
                target = target,
                kind = swiftpkg_minimum_os_kinds.binary,
                name = public_label_name,
                actual = ":{}".format(implementation_label_name),
                visibility = _target_visibility(pkg_ctx.pkg_info.expose_build_targets),
            ),
            _swift_binary_from_target(
                implementation_label_name,
                attrs,
            ),
        ]
    elif target.type == target_types.test:
        load_stmts = [swift_test_load_stmt, spm_minimum_os_test_load_stmt]
        decls = [
            _minimum_os_wrapper_decl(
                pkg_ctx = pkg_ctx,
                target = target,
                kind = swiftpkg_minimum_os_kinds.test,
                name = public_label_name,
                actual = ":{}".format(implementation_label_name),
                visibility = _target_visibility(pkg_ctx.pkg_info.expose_build_targets),
            ),
            _swift_test_from_target(
                implementation_label_name,
                attrs,
            ),
        ]
    elif target.type == target_types.macro:
        load_stmts = [swift_compiler_plugin_load_stmt]
        decls = [_swift_compiler_plugin_from_target(target, attrs)]
    else:
        fail("Unrecognized target type for a Swift target. type:", target.type)
    all_build_files.append(build_files.new(
        load_stmts = load_stmts,
        decls = decls,
    ))

    return build_files.merge(*all_build_files)

def _swift_library_from_target(name, attrs):
    # Mark swift_library targets as manual. We do this so that they are always
    # built from a leaf node which can provide critical configuration
    # information.
    attrs["tags"] = ["manual"]

    # SPM always includes the developer search paths when compiling Swift
    # library targets. So, we do too.
    attrs["always_include_developer_search_paths"] = True

    # To mimic SPM behavior we always link the library. This will become the
    # default in rules_swift 3.0, and we can remove it then.
    attrs["alwayslink"] = True

    return build_decls.new(
        kind = swift_kinds.library,
        name = name,
        attrs = attrs,
    )

def _swift_binary_from_target(name, attrs):
    attrs["tags"] = ["manual"]
    return build_decls.new(
        kind = swift_kinds.binary,
        name = name,
        attrs = attrs,
    )

def _swift_test_from_target(name, attrs):
    attrs["tags"] = ["manual"]
    return build_decls.new(
        kind = swift_kinds.test,
        name = name,
        attrs = attrs,
    )

def _swift_compiler_plugin_from_target(target, attrs):
    # Macros are set up as compiler plugins. We expose macro products as an
    # alias to the swift_compiler_plugin target.
    attrs["visibility"] = ["//visibility:public"]
    return build_decls.new(
        kind = swift_kinds.compiler_plugin,
        name = pkginfo_targets.bazel_label_name(target),
        attrs = attrs,
    )

# MARK: - Clang Targets

def _c_child_library(
        repository_ctx,
        name,
        attrs,
        rule_kind,
        srcs,
        language_standard = None,
        res_copts = None):
    child_attrs = dict(attrs)

    child_attrs["srcs"] = lists.flatten([srcs, attrs.get("srcs", [])])

    child_copts = list(attrs.get("copts", []))
    if res_copts:
        child_copts.extend(res_copts)
    if language_standard:
        child_copts.append("-std={}".format(language_standard))
    child_attrs["copts"] = child_copts

    return build_decls.new(
        rule_kind,
        name,
        attrs = _starlarkify_clang_attrs(repository_ctx, child_attrs),
    )

def _clang_target_build_file(repository_ctx, pkg_ctx, target):
    clang_src_info = target.clang_src_info
    if clang_src_info == None:
        fail("Expected `clang_src_info` to not be None.")
    modulemap_error = header_symlinks.modulemap_error(
        pkg_ctx.repo_name,
        pkg_ctx.header_symlinks,
        clang_src_info.hdrs,
    )
    if modulemap_error:
        fail(modulemap_error)
    all_build_files = []
    public_label_name = pkginfo_targets.bazel_label_name(target)
    implementation_label_name = pkginfo_targets.implementation_label_name(public_label_name)

    # These flags are used by SPM when compiling clang modules.
    copts = [
        # Enable 'blocks' language feature
        "-fblocks",
        # Synthesize retain and release calls for Objective-C pointers
        "-fobjc-arc",
        # Enable support for PIC macros
        "-fPIC",
        # The SWIFT_PACKAGE define is a magical value that SPM uses when it
        # builds clang libraries that will be used as Swift modules.
        "-DSWIFT_PACKAGE=1",
        # Module name
        "-fmodule-name={}".format(target.c99name),
    ]

    # SPM automatically passes each enabled trait name as a -D flag (SE-0450).
    for trait_name in pkg_ctx.pkg_info.enabled_traits:
        copts.append("-D" + trait_name)

    # SPM defines DEBUG=1 for clang targets when building for debug
    copts.append(
        bzl_selects.new(
            value = "-DDEBUG=1",
            condition = bazel_compilation_modes.label(bazel_compilation_modes.debug),
        ),
    )

    # Header symlinks removed from the repository are recreated by
    # `symlinked_header` targets. See `_new_for_header_symlinks`.
    target_links = header_symlinks.links_for_target(
        pkg_ctx.header_symlinks,
        target.path,
        public_includes = clang_src_info.public_includes,
        private_includes = clang_src_info.private_includes,
    )

    # Do not add the srcs from the clang_src_info, yet. We will do that at the
    # end of this function where we will create separate targets based upon the
    # type of source file.
    srcs = [
        ":{}".format(header_symlinks.label_name(link))
        for link in target_links.srcs
    ]
    deps = []

    local_includes = [
        bzl_selects.new(value = p, kind = _condition_kinds.private_includes)
        for p in clang_src_info.private_includes
    ]

    def _normalize_and_create_copt_define(value):
        normalized = scg.normalize_define_value(value)
        return "-D" + normalized

    all_settings = lists.compact([target.clang_settings, target.cxx_settings])
    for settings in all_settings:
        copts.extend(lists.flatten([
            bzl_selects.new_from_build_setting(
                bs,
                # Define values can contain spaces. Bazel requires that they
                # are already escaped.
                values_map_fn = _normalize_and_create_copt_define,
            )
            for bs in settings.defines
        ]))

        # Need to convert the headerSearchPaths to be relative to the
        # target path. We also do not want to lose any conditions that may
        # be attached.
        hsp_bss = [
            pkginfos.new_build_setting(
                kind = bs.kind,
                values = [
                    paths.join(target.path, p)
                    for p in bs.values
                ],
                condition = bs.condition,
            )
            for bs in settings.hdr_srch_paths
        ]
        local_includes.extend(lists.flatten([
            bzl_selects.new_from_build_setting(bs)
            for bs in hsp_bss
        ]))

        copts.extend(lists.flatten([
            bzl_selects.new_from_build_setting(bs)
            for bs in settings.unsafe_flags
        ]))

    copts.extend(local_includes)

    linkopts = []
    if target.linker_settings != None:
        linkopts.extend(lists.flatten([
            bzl_selects.new_from_build_setting(bs)
            for bs in target.linker_settings.linked_libraries
        ]))
        linkopts.extend(lists.flatten([
            bzl_selects.new_from_build_setting(bs)
            for bs in target.linker_settings.linked_frameworks
        ]))

    # Add frameworks detected from source files as linkopts
    # cc_library doesn't support sdk_frameworks, so we use -framework flags
    if clang_src_info.frameworks:
        for framework in clang_src_info.frameworks:
            platform_conditions = bazel_apple_platforms.for_framework(framework)
            for pc in platform_conditions:
                linkopts.append(
                    bzl_selects.new(
                        value = "-framework {}".format(framework),
                        condition = pc,
                    ),
                )

    # Assemble attributes

    attrs = {
        # To mimic SPM behavior we always link the library.
        "alwayslink": True,
        "copts": copts,
        "srcs": srcs,
        "visibility": _implementation_target_visibility(),
    }
    all_hdrs = clang_src_info.hdrs + [
        ":{}".format(header_symlinks.label_name(link))
        for link in target_links.hdrs
    ]
    if all_hdrs:
        hdrs = all_hdrs

        if clang_src_info.modulemap_path:
            # We add the custom module map to `hdrs` to insure it's part of the
            # inputs of downstream targets. Without this sandboxed or RBE builds
            # can fail.
            hdrs = hdrs + [clang_src_info.modulemap_path]

        attrs["hdrs"] = hdrs

    # A header symlink's directory goes in `includes`, which reaches the
    # explicit module precompile as well as the compiles, so that quoted
    # includes resolve through the output tree's symlink and the source tree.
    includes = clang_src_info.public_includes + [
        d
        for d in header_symlinks.include_dirs(target_links.hdrs + target_links.srcs)
        if d not in clang_src_info.public_includes
    ]
    if includes:
        attrs["includes"] = includes

    # A header symlink dangles in sandboxes and on remote executors unless its
    # target is an input too, and the target may be listed nowhere else (e.g.
    # msgpack-objective-C's `msgpack/msgpack.h`). Textual headers reach
    # dependents' compiles without becoming module headers.
    textual_hdrs = list(clang_src_info.textual_hdrs)
    for link in target_links.hdrs + target_links.srcs:
        if link.target not in textual_hdrs:
            textual_hdrs.append(link.target)
    if textual_hdrs:
        attrs["textual_hdrs"] = textual_hdrs

    deps.extend(
        lists.flatten([
            pkginfo_target_deps.bzl_select_list(pkg_ctx, td)
            for td in target.dependencies
        ]),
    )
    if linkopts:
        attrs["linkopts"] = linkopts
    if deps:
        attrs["deps"] = deps

    # Generate cc_xxx and objc_xxx targets.

    bzl_target_name = target.label.name
    decls = []
    child_dep_names = []
    load_stmts = []
    module_name = clang_src_info.module_name or target.c99name

    def _attrs_for_child(name):
        child_attrs = dict(attrs)
        manual_deps = manual_target_deps.deps_for_generated_target(
            pkg_ctx,
            name,
        )
        if manual_deps:
            child_deps = list(child_attrs.get("deps", []))
            child_deps.extend(manual_deps)
            child_attrs["deps"] = child_deps
        return child_attrs

    # Objective-C targets don't generate a modulemap for non-Swift target by
    # default. We also disable the rules_swift generation of modulemaps to
    # keep parity between consuming from Objective-C and Swift. Because of this
    # we need to generate our own modulemap for Objective-C targets. We only do
    # this if there isn't already a custom modulemap provided, matching the
    # behavior of SPM (https://github.com/swiftlang/swift-package-manager/blob/4073657e12dc7a9699c08c691acdc087d66eb453/Sources/Build/BuildDescription/ClangModuleBuildDescription.swift#L175-L193).
    #
    # See `generate_modulemap.bzl` for details on the modulemap generation.
    # See `//swiftpkg/tests/generate_modulemap_tests` package for a usage
    # example.
    if clang_src_info.modulemap_path:
        hint_module_map = clang_src_info.modulemap_path
    elif all_hdrs:
        modulemap_target_name = pkginfo_targets.modulemap_label_name(
            bzl_target_name,
        )
        load_stmts.append(swiftpkg_generate_modulemap_load_stmt)
        decls.append(
            build_decls.new(
                kind = swiftpkg_kinds.generate_modulemap,
                name = modulemap_target_name,
                attrs = {
                    # We can't get a full picture of transitive dependencies
                    # like rules_swift can (we would need to re-implement the
                    # clang aspect). `use` declarations are only needed when
                    # `-fmodules-decluse` is specified, so we are probably fine.
                    #
                    # Ideally long term the modulemap code in rules_swift can be
                    # added to `objc_library` as well so we can stop generating
                    # modulemaps entierly.
                    "deps": [],
                    "hdrs": all_hdrs,
                    "module_name": module_name,
                    "visibility": _implementation_target_visibility(),
                },
            ),
        )

        # By including the modulemap as a dep of the parent target it gets
        # propagated to all consumers automatically.
        child_dep_names.append(modulemap_target_name)

        hint_module_map = modulemap_target_name
    else:
        hint_module_map = None

    # Create an interop hint so rules_swift can propagate transitive
    # modulemaps correctly. Without this we won't get a modulemap generated
    # for xcframework imports.
    # `module_map` attr of `objc_library` is being removed.
    aspect_hint_target_name = pkginfo_targets.swift_hint_label_name(
        bzl_target_name,
    )
    load_stmts.append(swift_interop_hint_load_stmt)
    decls.append(
        build_decls.new(
            kind = swift_kinds.interop_hint,
            name = aspect_hint_target_name,
            attrs = {
                "module_map": hint_module_map,
                "module_name": module_name,
            },
        ),
    )
    attrs["aspect_hints"] = [aspect_hint_target_name]

    rule_kind = clang_kinds.library

    clang_apple_res_bundle_info = None
    if target.resources:
        clang_apple_res_bundle_info = _apple_resource_bundle_for_clang(
            pkg_ctx,
            target,
        )
        all_build_files.append(clang_apple_res_bundle_info.build_file)

    if clang_src_info.organized_srcs.c_srcs:
        child_name = "{}_c".format(bzl_target_name)
        child_dep_names.append(child_name)
        decls.append(
            _c_child_library(
                repository_ctx,
                name = child_name,
                attrs = _attrs_for_child(child_name),
                rule_kind = rule_kind,
                srcs = clang_src_info.organized_srcs.c_srcs +
                       clang_src_info.organized_srcs.other_srcs,
                language_standard = pkg_ctx.pkg_info.c_language_standard,
            ),
        )
    if clang_src_info.organized_srcs.cxx_srcs:
        child_name = "{}_cxx".format(bzl_target_name)
        child_dep_names.append(child_name)
        decls.append(
            _c_child_library(
                repository_ctx,
                name = child_name,
                attrs = _attrs_for_child(child_name),
                rule_kind = rule_kind,
                srcs = clang_src_info.organized_srcs.cxx_srcs +
                       clang_src_info.organized_srcs.other_srcs,
                language_standard = pkg_ctx.pkg_info.cxx_language_standard,
            ),
        )

    if clang_src_info.organized_srcs.assembly_srcs:
        child_name = "{}_assembly".format(bzl_target_name)
        child_dep_names.append(child_name)
        decls.append(
            _c_child_library(
                repository_ctx,
                name = child_name,
                attrs = _attrs_for_child(child_name),
                rule_kind = rule_kind,
                srcs = clang_src_info.organized_srcs.assembly_srcs +
                       clang_src_info.organized_srcs.other_srcs,
            ),
        )

    if target.objc_src_info != None:
        rule_kind = objc_kinds.library
        load_stmts.append(objc_library_load_stmt)

        # Enable clang module support.
        # https://bazel.build/reference/be/objective-c#objc_library.enable_modules
        attrs["enable_modules"] = True

        sdk_framework_bzl_selects = []
        for sf in target.objc_src_info.builtin_frameworks:
            platform_conditions = bazel_apple_platforms.for_framework(sf)
            for pc in platform_conditions:
                sdk_framework_bzl_selects.append(
                    bzl_selects.new(
                        value = sf,
                        kind = _condition_kinds.sdk_frameworks,
                        condition = pc,
                    ),
                )
        if sdk_framework_bzl_selects:
            attrs["sdk_frameworks"] = sdk_framework_bzl_selects

        res_copts = []
        res_objc_srcs = []
        res_objcxx_srcs = []
        if clang_apple_res_bundle_info and clang_apple_res_bundle_info.objc_accessor_hdr_label_name:
            res_objcxx_srcs = [
                ":{}".format(
                    clang_apple_res_bundle_info.objc_accessor_hdr_label_name,
                ),
            ]
            res_objc_srcs = res_objcxx_srcs + [
                ":{}".format(
                    clang_apple_res_bundle_info.objc_accessor_impl_label_name,
                ),
            ]

            # SPM provides a SWIFTPM_MODULE_BUNDLE macro to access the bundle for
            # ObjC code.  The header file contains the macro definition. It needs
            # to be available in every Objc source file. So, we specify the
            # -include flag specifying the header path.
            # https://github.com/apple/swift-package-manager/blob/8387798811c6cc43761c5e1b48df2d3412dc5de4/Sources/Build/BuildDescription/ClangTargetBuildDescription.swift#L390
            res_copts.append("-include$(location :{})".format(
                clang_apple_res_bundle_info.objc_accessor_hdr_label_name,
            ))

            # Private -I: `includes` would leak the header dir to dependents.
            res_copts.append("-I$(BINDIR)/external/{}/{}".format(
                repository_ctx.name,
                clang_apple_res_bundle_info.objc_accessor_hdr_label_name,
            ))

        if clang_src_info.organized_srcs.objc_srcs or res_objc_srcs:
            child_name = "{}_objc".format(bzl_target_name)
            child_dep_names.append(child_name)
            decls.append(
                _c_child_library(
                    repository_ctx,
                    name = child_name,
                    attrs = _attrs_for_child(child_name),
                    rule_kind = rule_kind,
                    srcs = clang_src_info.organized_srcs.objc_srcs +
                           clang_src_info.organized_srcs.other_srcs +
                           res_objc_srcs,
                    language_standard = pkg_ctx.pkg_info.c_language_standard,
                    res_copts = res_copts,
                ),
            )
        if clang_src_info.organized_srcs.objcxx_srcs:
            child_name = "{}_objcxx".format(bzl_target_name)
            child_dep_names.append(child_name)
            decls.append(
                _c_child_library(
                    repository_ctx,
                    name = child_name,
                    attrs = _attrs_for_child(child_name),
                    rule_kind = rule_kind,
                    srcs = clang_src_info.organized_srcs.objcxx_srcs +
                           clang_src_info.organized_srcs.other_srcs +
                           res_objcxx_srcs,
                    language_standard = pkg_ctx.pkg_info.cxx_language_standard,
                    res_copts = res_copts,
                ),
            )

    # Add the {cc,objc}_library that brings all of the child targets together.
    parent_attrs = {
        "deps": [
            ":{}".format(dname)
            for dname in child_dep_names
        ] + manual_target_deps.deps_for_target(pkg_ctx, target),
        "tags": ["manual"],
        "visibility": _implementation_target_visibility(),
    }
    if clang_apple_res_bundle_info:
        parent_attrs["data"] = _apple_resource_bundle_data(
            clang_apple_res_bundle_info.bundle_label_name,
        )
    decls.append(
        build_decls.new(
            rule_kind,
            implementation_label_name,
            attrs = _starlarkify_clang_attrs(repository_ctx, parent_attrs),
        ),
    )
    decls.append(
        _minimum_os_wrapper_decl(
            pkg_ctx = pkg_ctx,
            target = target,
            kind = swiftpkg_minimum_os_kinds.target,
            name = public_label_name,
            actual = ":{}".format(implementation_label_name),
            visibility = _target_visibility(pkg_ctx.pkg_info.expose_build_targets),
        ),
    )

    # Add cc/objc library load statements at the end
    load_stmts.append(cc_library_load_stmt)
    load_stmts.append(spm_minimum_os_target_load_stmt)
    if rule_kind == objc_kinds.library:
        load_stmts.append(objc_library_load_stmt)

    all_build_files.append(build_files.new(
        load_stmts = load_stmts,
        decls = decls,
    ))

    return build_files.merge(*all_build_files)

def _starlarkify_clang_attrs(repository_ctx, attrs):
    attrs = dict(**attrs)

    deps = attrs.get("deps")
    if deps:
        attrs["deps"] = bzl_selects.to_starlark(deps)

    # Short path relative to Bazel output base. This is typically used when
    # adding a path to a copt or linkeropt.
    ext_repo_path = paths.join("external", repository_ctx.name)

    # The `includes` attribute adds includes as -isystem which propagates
    # to cc_XXX that depend upon the library.  Providing includes as -I
    # only provides the includes for this target.
    # https://bazel.build/reference/be/c-cpp#cc_library.includes
    def _local_includes_transform(p):
        # Normalize the path and replace spaces with an escape sequence.
        normalized = paths.normalize(paths.join(ext_repo_path, p))
        normalized = normalized.replace(" ", "\\ ")
        return "-I{}".format(normalized)

    copts = attrs.get("copts")
    if copts:
        attrs["copts"] = bzl_selects.to_starlark(
            copts,
            kind_handlers = {
                _condition_kinds.header_search_path: bzl_selects.new_kind_handler(
                    transform = _local_includes_transform,
                ),
                _condition_kinds.private_includes: bzl_selects.new_kind_handler(
                    transform = _local_includes_transform,
                ),
            },
        )

    linkopts = attrs.get("linkopts")
    if linkopts:
        attrs["linkopts"] = bzl_selects.to_starlark(
            linkopts,
            kind_handlers = {
                _condition_kinds.linked_library: bzl_selects.new_kind_handler(
                    transform = lambda ll: "-l{}".format(ll),
                ),
                _condition_kinds.linked_framework: bzl_selects.new_kind_handler(
                    transform = lambda f: "-framework {}".format(f),
                ),
            },
        )

    sdk_frameworks = attrs.get("sdk_frameworks")
    if sdk_frameworks:
        attrs["sdk_frameworks"] = bzl_selects.to_starlark(
            sdk_frameworks,
        )

    return attrs

# MARK: - System Library Targets

def _extract_link_libraries_from_modulemap(repository_ctx, modulemap_path):
    """Extracts link declarations from a modulemap file.

    Parses the modulemap to find 'link' declarations and returns the library names.

    Args:
        repository_ctx: A `repository_ctx` instance.
        modulemap_path: Relative path to the modulemap file as a `string`.

    Returns:
        A `list` of library name `string` values (for `link "libname"` declarations).
    """
    if modulemap_path == None:
        return []

    # The modulemap_path is already the full relative path from the package root
    # (e.g., "Sources/GRDBSQLite/module.modulemap")
    full_modulemap_path = modulemap_path

    # Read the modulemap file
    modulemap_content = repository_ctx.read(full_modulemap_path)

    # Simple regex-style extraction of link declarations
    # Looking for: link "libname" or link framework "frameworkname"
    libraries = []
    lines = modulemap_content.split("\n")
    for line in lines:
        stripped = line.strip()

        # Skip lines that don't start with 'link'
        if not stripped.startswith("link "):
            continue

        # Remove 'link ' prefix
        rest = stripped[5:].strip()

        # Skip framework links - these require -framework linkopts which need
        # different handling (framework search paths, etc.). Not yet implemented.
        if rest.startswith("framework "):
            continue

        # Extract the library name from quotes
        if rest.startswith('"') and '"' in rest[1:]:
            end_quote = rest.index('"', 1)
            lib_name = rest[1:end_quote]
            libraries.append(lib_name)

    return libraries

def _system_library_build_file(repository_ctx, pkg_ctx, target):
    public_label_name = pkginfo_targets.bazel_label_name(target)
    implementation_label_name = pkginfo_targets.implementation_label_name(public_label_name)

    attrs = {
        "tags": ["manual"],
        "visibility": _implementation_target_visibility(),
    }

    # Standard C/Objc compilation flags from SPM
    copts = [
        "-fblocks",
        "-fobjc-arc",
        "-fPIC",
        "-DSWIFT_PACKAGE=1",
    ]
    attrs["copts"] = copts

    # Determine headers: prefer explicit headers from clang_src_info, fallback to glob
    if target.clang_src_info and target.clang_src_info.hdrs:
        attrs["hdrs"] = target.clang_src_info.hdrs
    else:
        hdrs_glob = paths.join(target.path, "**/*.h")
        attrs["hdrs"] = scg.new_fn_call("glob", [hdrs_glob])

    # Determine module map: use explicit if provided, otherwise let rules_swift auto-generate
    module_map_file = None
    if target.clang_src_info and target.clang_src_info.modulemap_path:
        module_map_file = target.clang_src_info.modulemap_path

    # Extract link libraries from modulemap and add as linkopts
    # This is important for system libraries that declare dependencies via modulemap
    link_libraries = _extract_link_libraries_from_modulemap(repository_ctx, module_map_file)

    if link_libraries:
        linkopts = ["-l{}".format(lib) for lib in link_libraries]
        attrs["linkopts"] = linkopts

    deps = manual_target_deps.deps_for_target(pkg_ctx, target)
    if deps:
        attrs["deps"] = deps

    # Create swift_interop_hint for Swift interop
    aspect_hint_target_name = pkginfo_targets.swift_hint_label_name(public_label_name)

    load_stmts = [
        swift_interop_hint_load_stmt,
        cc_library_load_stmt,
        spm_minimum_os_target_load_stmt,
    ]
    decls = []

    decls.append(
        build_decls.new(
            kind = swift_kinds.interop_hint,
            name = aspect_hint_target_name,
            attrs = {
                "module_map": module_map_file,
                "module_name": target.c99name,
            },
        ),
    )

    attrs["aspect_hints"] = [":{}".format(aspect_hint_target_name)]

    decls.append(
        build_decls.new(
            kind = clang_kinds.library,
            name = implementation_label_name,
            attrs = attrs,
        ),
    )
    decls.append(
        _minimum_os_wrapper_decl(
            pkg_ctx = pkg_ctx,
            target = target,
            kind = swiftpkg_minimum_os_kinds.target,
            name = public_label_name,
            actual = ":{}".format(implementation_label_name),
            visibility = _target_visibility(pkg_ctx.pkg_info.expose_build_targets),
        ),
    )

    return build_files.new(
        load_stmts = load_stmts,
        decls = decls,
    )

# MARK: - Apple xcframework Targets

def _xcframework_import_build_file(pkg_ctx, target, artifact_info):
    public_label_name = pkginfo_targets.bazel_label_name(target)
    implementation_label_name = pkginfo_targets.implementation_label_name(public_label_name)
    attrs = {}
    if artifact_info.link_type == link_types.static:
        load_stmts = [
            apple_static_xcframework_import_load_stmt,
            spm_minimum_os_target_load_stmt,
        ]
        kind = apple_kinds.static_xcframework_import

        # Firebase example requires that GoogleAppMeasurement symbols are
        # passed along.
        attrs["alwayslink"] = True
    elif artifact_info.link_type == link_types.dynamic:
        load_stmts = [
            apple_dynamic_xcframework_import_load_stmt,
            spm_minimum_os_target_load_stmt,
        ]
        kind = apple_kinds.dynamic_xcframework_import
    else:
        fail(
            """\
Unexpected link type for target. target: {target}, link_type: {link_type}, \
expected: {expected}\
""".format(
                target = target.name,
                link_type = artifact_info.link_type,
                expected = ", ".join([link_types.static, link_types.dynamic]),
            ),
        )
    glob = scg.new_fn_call(
        "glob",
        ["{xcframework_path}/**".format(xcframework_path = artifact_info.path)],
    )
    deps = manual_target_deps.deps_for_target(pkg_ctx, target)
    if deps:
        attrs["deps"] = deps
    decls = [
        build_decls.new(
            kind = kind,
            name = implementation_label_name,
            attrs = attrs | {
                "tags": ["manual"],
                "visibility": _implementation_target_visibility(),
                "xcframework_imports": glob,
            },
        ),
        _minimum_os_wrapper_decl(
            pkg_ctx = pkg_ctx,
            target = target,
            kind = swiftpkg_minimum_os_kinds.target,
            name = public_label_name,
            actual = ":{}".format(implementation_label_name),
            visibility = _target_visibility(pkg_ctx.pkg_info.expose_build_targets),
        ),
    ]
    return build_files.new(
        load_stmts = load_stmts,
        decls = decls,
    )

# MARK: - Apple Resource Group

def _sanitized_bundle_file_name(bundle_path):
    return bundle_path.replace(" ", "_").replace(".", "_").replace("(", "_").replace(")", "_")

def _apple_resource_bundle(target, package_name, default_localization, expose_build_targets):
    bzl_target_name = pkginfo_targets.bazel_label_name(target)
    bundle_label_name = pkginfo_targets.resource_bundle_label_name(bzl_target_name)
    bundle_name = pkginfo_targets.resource_bundle_name(package_name, target.c99name)
    infoplist_name = pkginfo_targets.resource_bundle_infoplist_label_name(
        bzl_target_name,
    )

    sorted_resources = sorted([
        r.path
        for r in target.resources
    ])
    resources = [
        r
        for r in sorted_resources
        if not r.endswith(".bundle")
    ]
    precompiled_bundles_and_labels = [
        (r, "{}_{}".format(bundle_label_name, _sanitized_bundle_file_name(r.split("/")[-1])))
        for r in sorted_resources
        if r.endswith(".bundle")
    ]
    precompiled_bundle_resource_labels = [bundle_pair[1] for bundle_pair in precompiled_bundles_and_labels]

    load_stmts = [
        apple_resource_bundle_load_stmt,
        swiftpkg_resource_bundle_infoplist_load_stmt,
    ]
    decls = [
        build_decls.new(
            kind = swiftpkg_kinds.resource_bundle_infoplist,
            name = infoplist_name,
            attrs = {
                "region": default_localization,
            },
        ),
        build_decls.new(
            kind = apple_kinds.resource_bundle,
            name = bundle_label_name,
            attrs = {
                "bundle_name": bundle_name,
                "infoplists": [":{}".format(infoplist_name)],
                # Based upon the code in SPM, it looks like they only support unstructured resources.
                # https://github.com/apple/swift-package-manager/blob/main/Sources/PackageModel/Resource.swift#L25-L33
                "resources": resources + [":{}".format(bundle_label) for bundle_label in precompiled_bundle_resource_labels],
                "visibility": _target_visibility(expose_build_targets),
            },
        ),
    ]

    if len(precompiled_bundles_and_labels) > 0:
        load_stmts.append(apple_resource_bundle_import_load_stmt)
        for precompiled_bundle, precompiled_bundle_label_name in precompiled_bundles_and_labels:
            decls.append(
                build_decls.new(
                    kind = apple_kinds.apple_bundle_import,
                    name = precompiled_bundle_label_name,
                    attrs = {
                        "bundle_imports": scg.new_fn_call(
                            "glob",
                            ["{precompiled_bundle}/**/*".format(precompiled_bundle = precompiled_bundle)],
                        ),
                    },
                ),
            )

    return struct(
        bundle_name = bundle_name,
        bundle_label_name = bundle_label_name,
        build_file = build_files.new(load_stmts = load_stmts, decls = decls),
    )

def _apple_resource_bundle_data(bundle_label_name):
    """Returns a `select()` attaching the Apple resource bundle only on Apple platforms.

    rules_apple's resource bundles require a resolved Apple platform constraint, so
    depending on one unconditionally breaks non-Apple (e.g. Linux) builds. Gating the
    `data` attachment behind the Apple platform conditions keeps the bundle on Apple
    targets while leaving non-Apple targets with no bundle dependency.

    Args:
        bundle_label_name: The resource bundle target name as a `string`.

    Returns:
        A `select()` expression for the `data` attribute.
    """
    return bzl_selects.to_starlark([
        bzl_selects.new(
            value = ":{}".format(bundle_label_name),
            condition = "@apple_support//configs:apple",
        ),
    ])

def _apple_resource_bundle_for_swift(pkg_ctx, target):
    apple_res_bundle_info = _apple_resource_bundle(
        target,
        pkg_ctx.pkg_info.name,
        pkg_ctx.pkg_info.default_localization,
        pkg_ctx.pkg_info.expose_build_targets,
    )

    # Apparently, SPM provides a `Bundle.module` accessor. So, we do too.
    # https://stackoverflow.com/questions/63237395/generating-resource-bundle-accessor-type-bundle-has-no-member-module
    accessor_label_name = pkginfo_targets.resource_bundle_accessor_label_name(
        pkginfo_targets.bazel_label_name(target),
    )
    return struct(
        bundle_label_name = apple_res_bundle_info.bundle_label_name,
        accessor_label_name = accessor_label_name,
        build_file = build_files.merge(
            apple_res_bundle_info.build_file,
            build_files.new(
                load_stmts = [swiftpkg_resource_bundle_accessor_load_stmt],
                decls = [
                    build_decls.new(
                        kind = swiftpkg_kinds.resource_bundle_accessor,
                        name = accessor_label_name,
                        attrs = {
                            "bundle_name": apple_res_bundle_info.bundle_name,
                        },
                    ),
                ],
            ),
        ),
    )

def _apple_resource_bundle_for_clang(pkg_ctx, target):
    apple_res_bundle_info = _apple_resource_bundle(
        target,
        pkg_ctx.pkg_info.name,
        pkg_ctx.pkg_info.default_localization,
        pkg_ctx.pkg_info.expose_build_targets,
    )
    all_build_files = [apple_res_bundle_info.build_file]
    objc_accessor_hdr_label_name = None
    objc_accessor_impl_label_name = None
    if target.objc_src_info:
        bzl_target_name = pkginfo_targets.bazel_label_name(target)
        objc_accessor_hdr_label_name = pkginfo_targets.objc_resource_bundle_accessor_hdr_label_name(
            bzl_target_name,
        )
        objc_accessor_impl_label_name = pkginfo_targets.objc_resource_bundle_accessor_impl_label_name(
            bzl_target_name,
        )
        all_build_files.append(
            build_files.new(
                load_stmts = [
                    swiftpkg_objc_resource_bundle_accessor_hdr_load_stmt,
                    swiftpkg_objc_resource_bundle_accessor_impl_load_stmt,
                ],
                decls = [
                    build_decls.new(
                        kind = swiftpkg_kinds.objc_resource_bundle_accessor_hdr,
                        name = objc_accessor_hdr_label_name,
                        attrs = {
                            "module_name": target.c99name,
                        },
                    ),
                    build_decls.new(
                        kind = swiftpkg_kinds.objc_resource_bundle_accessor_impl,
                        name = objc_accessor_impl_label_name,
                        attrs = {
                            "bundle_name": apple_res_bundle_info.bundle_name,
                            "extension": "m",
                            "module_name": target.c99name,
                        },
                    ),
                ],
            ),
        )
    return struct(
        bundle_label_name = apple_res_bundle_info.bundle_label_name,
        objc_accessor_hdr_label_name = objc_accessor_hdr_label_name,
        objc_accessor_impl_label_name = objc_accessor_impl_label_name,
        build_file = build_files.merge(*all_build_files),
    )

# MARK: - Products Entry Point

def _new_for_products(pkg_ctx):
    bld_files = lists.compact([
        _new_for_product(pkg_ctx, prod)
        for prod in pkg_ctx.pkg_info.products
    ])

    # If we did not generate any build files, return an empty one.
    if len(bld_files) == 0:
        return build_files.new()
    return build_files.merge(*bld_files)

def _new_for_product(pkg_ctx, product):
    prod_type = product.type
    if prod_type.is_executable:
        return _executable_product_build_file(pkg_ctx, product)
    elif prod_type.is_library:
        return _library_product_build_file(pkg_ctx, product)
    elif prod_type.is_macro:
        return _alias_for_macro_build_file(pkg_ctx, product)

    # GH046: Check for plugin product
    return None

def _executable_product_build_file(pkg_ctx, product):
    pkg_info = pkg_ctx.pkg_info
    repo_name = pkg_ctx.repo_name

    # Retrieve the targets
    targets = [
        pkginfo_targets.get(pkg_info.targets, tname)
        for tname in product.targets
    ]

    targets_len = len(targets)
    if targets_len == 1:
        target = targets[0]
        if target.type == target_types.executable:
            # If the alias name will have the same name as the target, then do not create the alias.
            label = pkginfo_targets.bazel_label(target, repo_name)
            if label.name == product.name:
                return None

            # Create an alias to the binary target created in the target package.
            return build_files.new(
                decls = [
                    build_decls.new(
                        native_kinds.alias,
                        product.name,
                        attrs = {
                            "actual": bazel_labels.normalize(label),
                            "visibility": ["//visibility:public"],
                        },
                    ),
                ],
            )
        else:
            # This is an old-style (pre-5.4) configuration where an executable
            # product references a regular target.
            # Create the binary target here.
            implementation_name = pkginfo_targets.implementation_label_name(product.name)
            return build_files.new(
                load_stmts = [
                    load_statements.new(swift_location, swift_kinds.binary),
                    spm_minimum_os_binary_load_stmt,
                ],
                decls = [
                    _minimum_os_wrapper_decl(
                        pkg_ctx = pkg_ctx,
                        target = target,
                        kind = swiftpkg_minimum_os_kinds.binary,
                        name = product.name,
                        actual = ":{}".format(implementation_name),
                        visibility = ["//visibility:public"],
                    ),
                    _swift_binary_from_product(pkg_ctx, product, target),
                ],
            )
    elif targets_len > 1:
        fail("Multiple targets specified for an executable product. name:", product.name)
    else:
        fail("Did not find any targets associated with product. name:", product.name)

def _library_product_build_file(pkg_ctx, product):
    # A library product can reference one or more Swift targets. Hence a
    # dependency on a library product is a shorthand for depend upon all of the
    # Swift targets that is associated with the product. We use a
    # `swift_library_group` to represent this.
    target_labels = []
    for tname in product.targets:
        target = lists.find(pkg_ctx.pkg_info.targets, lambda t: t.name == tname)
        if target == None:
            fail("Did not find a target named {}.".format(tname))
        target_labels.extend(
            pkginfo_target_deps.labels_for_target(pkg_ctx.repo_name, target),
        )

    if len(target_labels) == 0:
        fail("No targets specified for a library product. name:", product.name)

    deps = [
        bazel_labels.normalize(label)
        for label in target_labels
    ]
    target_label_set = sets.make(deps)
    binary_target_dep_pairs = sets.make()
    for target in pkg_ctx.pkg_info.targets:
        if product.name not in target.product_memberships:
            continue
        for target_dep in target.dependencies:
            dep_target_name = None
            if target_dep.target:
                dep_target_name = target_dep.target.target_name
            elif target_dep.by_name:
                dep_target_name = target_dep.by_name.name
            if not dep_target_name:
                continue
            dep_target = pkginfo_targets.get(
                targets = pkg_ctx.pkg_info.targets,
                name = dep_target_name,
                fail_if_not_found = False,
            )
            if not dep_target or dep_target.type != target_types.binary:
                continue
            for binary_target_dep in pkginfo_target_deps.bzl_select_list(
                pkg_ctx,
                target_dep,
            ):
                for label in binary_target_dep.value:
                    if not sets.contains(target_label_set, label):
                        sets.insert(
                            binary_target_dep_pairs,
                            (binary_target_dep.condition, label),
                        )

    binary_target_dep_pairs_list = sets.to_list(binary_target_dep_pairs)
    unconditional_binary_target_labels = sets.make([
        label
        for (condition, label) in binary_target_dep_pairs_list
        if condition == None
    ])
    binary_target_deps = [
        bzl_selects.new(
            value = label,
            kind = pkginfo_target_deps.target_dep_kind,
            condition = condition,
        )
        for (condition, label) in binary_target_dep_pairs_list
        if condition == None or not sets.contains(
            unconditional_binary_target_labels,
            label,
        )
    ]
    deps.extend(binary_target_deps)
    return build_files.new(
        load_stmts = [swift_library_group_load_stmt],
        decls = [
            build_decls.new(
                swift_kinds.library_group,
                product.name,
                attrs = {
                    "deps": bzl_selects.to_starlark(deps),
                    "visibility": ["//visibility:public"],
                },
            ),
        ],
    )

def _swift_binary_from_product(pkg_ctx, product, dep_target):
    implementation_name = pkginfo_targets.implementation_label_name(product.name)
    deps = [bazel_labels.normalize(
        pkginfo_targets.bazel_label(dep_target, repo_name = pkg_ctx.repo_name),
    )]
    deps.extend(manual_target_deps.deps_for_product(pkg_ctx, product))
    return build_decls.new(
        kind = swift_kinds.binary,
        name = implementation_name,
        attrs = {
            "deps": deps,
            "tags": ["manual"],
            "visibility": _implementation_target_visibility(),
        },
    )

def _alias_for_macro_build_file(pkg_ctx, product):
    if len(product.targets) != 1:
        fail("""\
Expected only one target for the macro product {name} but received {count}.\
""".format(
            name = product.name,
            count = len(product.targets),
        ))
    target = pkginfo_targets.get(pkg_ctx.pkg_info.targets, product.targets[0])
    label_name = pkginfo_targets.bazel_label_name(target)
    return build_files.new(
        decls = [
            build_decls.new(
                native_kinds.alias,
                product.name,
                attrs = {
                    "actual": ":{}".format(label_name),
                    "visibility": ["//visibility:public"],
                },
            ),
        ],
    )

# MARK: - License

def _new_for_license(pkg_info, license):
    packageinfo_target_name = "package_info.rspm"
    decls = [
        build_decls.new(
            rules_license_kinds.package_info,
            packageinfo_target_name,
            attrs = {
                "package_name": pkg_info.name,
                "package_url": pkg_info.url,
                "package_version": pkg_info.version,
            },
        ),
    ]
    default_package_metadata = [":{}".format(packageinfo_target_name)]
    load_stmts = [rules_license_package_info_load_stmt]

    if license:
        license_target_name = "license.rspm"
        decls.append(
            build_decls.new(
                rules_license_kinds.license,
                license_target_name,
                attrs = {
                    "license_text": license,
                },
            ),
        )
        load_stmts.append(rules_license_license_load_stmt)
        default_package_metadata.insert(0, ":{}".format(license_target_name))

    return build_files.new(
        load_stmts = load_stmts,
        package_attrs = {"default_package_metadata": default_package_metadata},
        decls = decls,
    )

# MARK: - Build targets encapsulation

def _target_visibility(expose_build_targets):
    return ["//visibility:public"] if expose_build_targets else ["//:__subpackages__"]

def _implementation_target_visibility():
    return ["//:__subpackages__"]

def _minimum_os_wrapper_decl(pkg_ctx, target, kind, name, actual, visibility):
    attrs = {
        "deps": [actual],
        "visibility": visibility,
    }

    # Test targets are not derived individually because `repo_rules` never
    # generates them (their test-only dependencies may be unresolved). If
    # that changes, derive them in `minimum_os_versions.for_targets` and read
    # their dependencies' floors in `pkg_ctxs`.
    effective = pkg_ctx.minimum_os_versions
    versions = effective.targets.get(target.name, effective.package)
    floors = effective.floor.targets.get(target.name, effective.floor.package)
    attrs.update(minimum_os_versions.transition_attrs(versions, floors))
    return build_decls.new(
        kind = kind,
        name = name,
        attrs = attrs,
    )

# MARK: - Constants and API Definition

swift_location = "@build_bazel_rules_swift//swift:swift.bzl"

swift_kinds = struct(
    library = "swift_library",
    library_group = "swift_library_group",
    binary = "swift_binary",
    test = "swift_test",
    c_module = "swift_c_module",
    compiler_plugin = "swift_compiler_plugin",
    interop_hint = "swift_interop_hint",
)

swift_library_load_stmt = load_statements.new(
    swift_location,
    swift_kinds.library,
)

swift_library_group_load_stmt = load_statements.new(
    swift_location,
    swift_kinds.library_group,
)

swift_binary_load_stmt = load_statements.new(
    swift_location,
    swift_kinds.binary,
)

swift_c_module_load_stmt = load_statements.new(
    swift_location,
    swift_kinds.c_module,
)

swift_compiler_plugin_load_stmt = load_statements.new(
    swift_location,
    swift_kinds.compiler_plugin,
)

swift_interop_hint_load_stmt = load_statements.new(
    swift_location,
    swift_kinds.interop_hint,
)

swift_test_load_stmt = load_statements.new(swift_location, swift_kinds.test)

swiftpkg_minimum_os_transition_location = "@rules_swift_package_manager//swiftpkg/internal:minimum_os_transition.bzl"

swiftpkg_minimum_os_kinds = struct(
    binary = "spm_minimum_os_binary",
    target = "spm_minimum_os_target",
    test = "spm_minimum_os_test",
)

spm_minimum_os_binary_load_stmt = load_statements.new(
    swiftpkg_minimum_os_transition_location,
    swiftpkg_minimum_os_kinds.binary,
)

spm_minimum_os_target_load_stmt = load_statements.new(
    swiftpkg_minimum_os_transition_location,
    swiftpkg_minimum_os_kinds.target,
)

spm_minimum_os_test_load_stmt = load_statements.new(
    swiftpkg_minimum_os_transition_location,
    swiftpkg_minimum_os_kinds.test,
)

clang_kinds = struct(
    library = "cc_library",
)

clang_location = "@rules_cc//cc:defs.bzl"

cc_library_load_stmt = load_statements.new(
    clang_location,
    clang_kinds.library,
)

objc_kinds = struct(
    library = "objc_library",
)

objc_location = "@rules_cc//cc:defs.bzl"

objc_library_load_stmt = load_statements.new(
    objc_location,
    objc_kinds.library,
)

native_kinds = struct(
    alias = "alias",
)

rules_license_license_location = "@rules_license//rules:license.bzl"
rules_license_package_info_location = "@rules_license//rules:package_info.bzl"

rules_license_kinds = struct(
    license = "license",
    package_info = "package_info",
)

rules_license_license_load_stmt = load_statements.new(
    rules_license_license_location,
    rules_license_kinds.license,
)

rules_license_package_info_load_stmt = load_statements.new(
    rules_license_package_info_location,
    rules_license_kinds.package_info,
)

skylib_build_test_location = "@bazel_skylib//rules:build_test.bzl"

skylib_kinds = struct(
    build_test = "build_test",
)

skylib_build_test_load_stmt = load_statements.new(
    skylib_build_test_location,
    skylib_kinds.build_test,
)

swiftpkg_build_files = struct(
    new_for_header_symlinks = _new_for_header_symlinks,
    new_for_license = _new_for_license,
    new_for_target = _new_for_target,
    new_for_products = _new_for_products,
    new_for_product = _new_for_product,
)

apple_kinds = struct(
    static_xcframework_import = "apple_static_xcframework_import",
    dynamic_xcframework_import = "apple_dynamic_xcframework_import",
    resource_bundle = "apple_resource_bundle",
    apple_bundle_import = "apple_bundle_import",
)

apple_apple_location = "@build_bazel_rules_apple//apple:apple.bzl"

apple_resources_location = "@build_bazel_rules_apple//apple:resources.bzl"

apple_static_xcframework_import_load_stmt = load_statements.new(
    apple_apple_location,
    apple_kinds.static_xcframework_import,
)

apple_dynamic_xcframework_import_load_stmt = load_statements.new(
    apple_apple_location,
    apple_kinds.dynamic_xcframework_import,
)

apple_resource_bundle_load_stmt = load_statements.new(
    apple_resources_location,
    apple_kinds.resource_bundle,
)

apple_resource_bundle_import_load_stmt = load_statements.new(
    apple_resources_location,
    apple_kinds.apple_bundle_import,
)

swiftpkg_kinds = struct(
    generate_modulemap = "generate_modulemap",
    objc_resource_bundle_accessor_hdr = "objc_resource_bundle_accessor_hdr",
    objc_resource_bundle_accessor_impl = "objc_resource_bundle_accessor_impl",
    resource_bundle_accessor = "resource_bundle_accessor",
    resource_bundle_infoplist = "resource_bundle_infoplist",
    symlinked_header = "symlinked_header",
)

swiftpkg_build_defs_location = "@rules_swift_package_manager//swiftpkg:build_defs.bzl"

swiftpkg_symlinked_header_load_stmt = load_statements.new(
    swiftpkg_build_defs_location,
    swiftpkg_kinds.symlinked_header,
)

swiftpkg_generate_modulemap_load_stmt = load_statements.new(
    swiftpkg_build_defs_location,
    swiftpkg_kinds.generate_modulemap,
)

swiftpkg_objc_resource_bundle_accessor_hdr_load_stmt = load_statements.new(
    swiftpkg_build_defs_location,
    swiftpkg_kinds.objc_resource_bundle_accessor_hdr,
)

swiftpkg_objc_resource_bundle_accessor_impl_load_stmt = load_statements.new(
    swiftpkg_build_defs_location,
    swiftpkg_kinds.objc_resource_bundle_accessor_impl,
)

swiftpkg_resource_bundle_accessor_load_stmt = load_statements.new(
    swiftpkg_build_defs_location,
    swiftpkg_kinds.resource_bundle_accessor,
)

swiftpkg_resource_bundle_infoplist_load_stmt = load_statements.new(
    swiftpkg_build_defs_location,
    swiftpkg_kinds.resource_bundle_infoplist,
)

_condition_kinds = struct(
    private_includes = "_privateIncludes",
    sdk_frameworks = "_sdkFrameworks",
    header_search_path = build_setting_kinds.header_search_path,
    linked_framework = build_setting_kinds.linked_framework,
    linked_library = build_setting_kinds.linked_library,
)
