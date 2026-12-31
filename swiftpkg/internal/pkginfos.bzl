"""API for creating and loading Swift package information."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//lib:sets.bzl", "sets")
load("@cgrindel_bazel_starlib//bzllib:defs.bzl", "lists")
load(
    "//config_settings/spm/configuration:configurations.bzl",
    spm_configurations = "configurations",
)
load(
    "//config_settings/spm/platform:platforms.bzl",
    spm_platforms = "platforms",
)
load(":apple_builtin.bzl", "apple_builtin")
load(":clang_files.bzl", "clang_files")
load(":manifest_swiftc_args.bzl", "manifest_swiftc_args")
load(":objc_files.bzl", "objc_files")
load(":pkginfo_dependencies.bzl", "pkginfo_dependencies")
load(":pkginfo_targets.bzl", "pkginfo_targets")
load(":repository_files.bzl", "repository_files")
load(":repository_utils.bzl", "repository_utils")
load(":resource_files.bzl", "resource_files")
load(":semver.bzl", "semver")
load(":swift_files.bzl", "swift_files")
load(":validations.bzl", "validations")

_DEFAULT_LOCALIZATION = "en"

# The well-known trait name that SPM uses (SE-0450) to determine which traits
# are enabled by default when no explicit trait selection is provided.
_DEFAULT_TRAIT_NAME = "default"

def _package_command_args(
        subcommand_args,
        registries_directory = None,
        replace_scm_with_registry = False):
    args = ["swift", "package"] + manifest_swiftc_args.BAZEL_DEFINE

    if registries_directory:
        args.extend(["--config-path", registries_directory])
    if replace_scm_with_registry:
        args.append("--replace-scm-with-registry")
    args.extend(subcommand_args)

    return args

def _dump_package_args(
        registries_directory = None,
        replace_scm_with_registry = False):
    return _package_command_args(
        ["dump-package"],
        registries_directory = registries_directory,
        replace_scm_with_registry = replace_scm_with_registry,
    )

def _describe_package_args(
        registries_directory = None,
        replace_scm_with_registry = False):
    return _package_command_args(
        ["describe", "--type", "json"],
        registries_directory = registries_directory,
        replace_scm_with_registry = replace_scm_with_registry,
    )

def _get_dump_manifest(
        repository_ctx,
        env = {},
        working_directory = "",
        debug_path = None,
        cache_path = None,
        registries_directory = None,
        replace_scm_with_registry = False):
    """Returns a dict representing the package dump for an SPM package.

    Args:
        repository_ctx: A `repository_ctx`.
        env: A `dict` of environment variables that will be included in the
             command execution.
        working_directory: A `string` specifying the directory for the SPM package.
        debug_path: A `string` specifying the directory path where to  write the
            JSON file.
        cache_path: Optional. A `string` specifying the directory path where to
            read or write cached JSON.
        registries_directory: Optional. The directory containing the
            configuration file for setting a Swift Package Registry.
        replace_scm_with_registry: Optional. A `bool` specifying whether to
            replace SCM references with registry references.

    Returns:
        A `dict` representing an SPM package dump.
    """
    debug_json_path = None
    if debug_path == None:
        debug_path = str(repository_ctx.path("."))
    debug_json_path = paths.join(debug_path, "dump.json")

    cached_json_path = None
    if cache_path:
        cached_json_path = paths.join(cache_path, "dump.json")

    return repository_utils.parsed_json_from_spm_command(
        repository_ctx,
        _dump_package_args(
            registries_directory = registries_directory,
            replace_scm_with_registry = replace_scm_with_registry,
        ),
        env = env,
        working_directory = working_directory,
        debug_json_path = debug_json_path,
        cached_json_path = cached_json_path,
    )

def _get_desc_manifest(
        repository_ctx,
        env = {},
        working_directory = "",
        debug_path = None,
        cache_path = None,
        registries_directory = None,
        replace_scm_with_registry = False):
    """Returns a dict representing the package description for an SPM package.

    Args:
        repository_ctx: A `repository_ctx`.
        env: A `dict` of environment variables that will be included in the
             command execution.
        working_directory: A `string` specifying the directory for the SPM package.
        debug_path: A `string` specifying the directory path where to  write the
            JSON file.
        cache_path: Optional. A `string` specifying the directory path where to
            read or write cached JSON.
        registries_directory: Optional. The directory containing the
            configuration file for setting a Swift Package Registry.
        replace_scm_with_registry: Optional. A `bool` specifying whether to
            replace SCM references with registry references.

    Returns:
        A `dict` representing an SPM package description.
    """
    debug_json_path = None
    if debug_path == None:
        debug_path = str(repository_ctx.path("."))
    debug_json_path = paths.join(debug_path, "desc.json")

    cached_json_path = None
    if cache_path:
        cached_json_path = paths.join(cache_path, "desc.json")

    return repository_utils.parsed_json_from_spm_command(
        repository_ctx,
        _describe_package_args(
            registries_directory = registries_directory,
            replace_scm_with_registry = replace_scm_with_registry,
        ),
        env = env,
        working_directory = working_directory,
        debug_json_path = debug_json_path,
        cached_json_path = cached_json_path,
    )

def _get(
        repository_ctx,
        directory,
        env = {},
        debug_path = None,
        cached_json_directory = None,
        resolved_pkg_map = None,
        collect_src_info = True,
        registries_directory = None,
        replace_scm_with_registry = False):
    """Retrieves the package information for the Swift package defined at the \
    specified directory.

    Args:
        repository_ctx: A `repository_ctx`.
        directory: The path for the Swift package (`string`).
        env: A `dict` of environment variables that will be included in the
            command execution.
        debug_path: Optional. The path where to write debug files (e.g. JSON)
            as a `string`.
        cached_json_directory: Optional. A `string` specifying the directory
            where JSON output from SPM commands can be cached.
        resolved_pkg_map: Optional. A `dict` of representing the
            `Package.resolved` JSON.
        collect_src_info: Optional. A `bool` specifying whether source
            information should be collected for the package.
        registries_directory: Optional. The directory containing the
            configuration file for setting a Swift Package Registry.
        replace_scm_with_registry: Optional. A `bool` specifying whether to
            replace SCM references with registry references.

    Returns:
        A `struct` representing the package information as returned by
        `pkginfos.new()`.
    """
    directory = str(repository_ctx.path(directory))

    if debug_path:
        if not paths.is_absolute(debug_path):
            # For backwards compatibility, resolve relative to the working directory.
            debug_path = paths.join(directory, debug_path)

    dump_manifest = _get_dump_manifest(
        repository_ctx,
        env = env,
        working_directory = directory,
        debug_path = debug_path,
        cache_path = cached_json_directory,
        registries_directory = registries_directory,
        replace_scm_with_registry = replace_scm_with_registry,
    )
    desc_manifest = _get_desc_manifest(
        repository_ctx,
        env = env,
        working_directory = directory,
        debug_path = debug_path,
        cache_path = cached_json_directory,
        registries_directory = registries_directory,
        replace_scm_with_registry = replace_scm_with_registry,
    )

    # Ensure package and local dependency paths are absolute even if the
    # parsed JSON has been normalized to relative paths for cache portability.
    pkg_path = desc_manifest["path"]
    if not paths.is_absolute(pkg_path):
        pkg_path = paths.normalize(paths.join(directory, pkg_path))
        desc_manifest["path"] = pkg_path

    for dep_map in desc_manifest.get("dependencies", []):
        if dep_map.get("type") != "fileSystem":
            continue
        dep_path = dep_map["path"]
        if not paths.is_absolute(dep_path):
            dep_map["path"] = paths.normalize(paths.join(pkg_path, dep_path))

    pkg_info = _new_from_parsed_json(
        repository_ctx = repository_ctx,
        dump_manifest = dump_manifest,
        desc_manifest = desc_manifest,
        collect_src_info = collect_src_info,
        resolved_pkg_map = resolved_pkg_map,
    )

    # Dump the merged pkg_info for debug purposes
    json_str = json.encode_indent(pkg_info, indent = "  ")
    json_str = repository_utils.replace_working_directory(json_str, directory)
    repository_ctx.file("pkg_info.json", content = json_str, executable = False)

    return pkg_info

def _new_dependency_from_desc_json_map(dep_names_by_id, dep_map, resolved_dep_map = None):
    identity = dep_map["identity"]
    type = dep_map["type"]
    name = dep_names_by_id.get(identity)
    if name == None and "." in identity:
        # With `--replace-scm-with-registry`, SwiftPM 6.3 (Xcode 27) can report a
        # dependency's registry identity (`scope.name`) in `describe` while
        # `dump-package` keeps its source control identity (`name`). For example,
        # Firebase's test-only OCMock dependency is `erikdoe.ocmock` in one and
        # `ocmock` in the other. Fall back to the source control identity.
        name = dep_names_by_id.get(identity.split(".", 1)[1])
    if name == None:
        fail("Did not find dependency name for {identity}".format(
            identity = identity,
        ))

    source_control = None
    file_system = None
    registry = None

    if type == "sourceControl":
        # If the dependency is in the resolved map use that pin,
        # otherwise, create a new pin with no state. This may be used
        # by downstream logic to access things like the url of a
        # package dependency that has not yet been resolved.
        if resolved_dep_map:
            pin = _new_pin_from_resolved_dep_map(resolved_dep_map)
        else:
            pin = _new_pin(
                identity = identity,
                kind = type,
                location = dep_map["url"],
                state = None,
            )
        source_control = _new_source_control(
            pin = pin,
        )
    elif type == "fileSystem":
        file_system = _new_file_system(path = dep_map["path"])
    elif type == "registry":
        pin = None
        if resolved_dep_map:
            pin = _new_pin_from_resolved_dep_map(resolved_dep_map)
        registry = _new_registry(
            pin = pin,
        )
    else:
        fail("Unrecognized dependency type {type} for {identity}.".format(
            type = type,
            identity = identity,
        ))

    return _new_dependency(
        identity = identity,
        name = name,
        source_control = source_control,
        file_system = file_system,
        registry = registry,
    )

def _new_pin_from_resolved_dep_map(resolved_dep_map):
    state_map = resolved_dep_map["state"]
    return _new_pin(
        identity = resolved_dep_map["identity"],
        kind = resolved_dep_map["kind"],
        location = resolved_dep_map["location"],
        state = _new_pin_state(
            revision = state_map.get("revision"),
            version = state_map.get("version"),
        ),
    )

def _new_product_from_desc_json_map(prd_map):
    does_not_exist = struct(exists = False)

    prd_type_map = prd_map["type"]
    executable = (
        prd_type_map.get("executable", default = does_not_exist) != does_not_exist
    )
    plugin = (
        prd_type_map.get("plugin", default = does_not_exist) != does_not_exist
    )
    macro = (
        prd_type_map.get("macro", default = does_not_exist) != does_not_exist
    )
    library = None
    lib_list = prd_type_map.get("library")
    if lib_list != None and len(lib_list) > 0:
        library = _new_library_type(lib_list[0])
    prd_type = _new_product_type(
        executable = executable,
        library = library,
        plugin = plugin,
        macro = macro,
    )

    return _new_product(
        name = prd_map["name"],
        targets = prd_map["targets"],
        type = prd_type,
    )

def _enabled_traits_from_dump_manifest(dump_manifest):
    """Compute the sorted list of enabled trait names from the dump manifest.

    Finds the "default" trait and recursively resolves its enabledTraits.
    Pre-6.1 packages without a traits array return an empty list.

    Args:
        dump_manifest: A `dict` representing the parsed dump JSON.

    Returns:
        A sorted `list` of enabled trait name strings.
    """
    traits_list = dump_manifest.get("traits", [])
    if not traits_list:
        return []

    # Build a map from trait name to its enabledTraits list
    traits_by_name = {}
    for trait in traits_list:
        traits_by_name[trait["name"]] = trait.get("enabledTraits", [])

    # Find the default trait's enabled traits
    default_enabled = traits_by_name.get(_DEFAULT_TRAIT_NAME, [])
    if not default_enabled:
        return []

    # Recursively resolve transitive trait enablement
    resolved = sets.make()
    worklist = list(default_enabled)
    for _iteration in range(len(traits_list) * 2):
        if not worklist:
            break
        trait_name = worklist.pop(0)
        if sets.contains(resolved, trait_name):
            continue
        sets.insert(resolved, trait_name)
        for transitive in traits_by_name.get(trait_name, []):
            if not sets.contains(resolved, transitive):
                worklist.append(transitive)

    return sorted(sets.to_list(resolved))

def _trait_condition_satisfied(condition_traits, enabled_traits):
    """Returns True if all traits in the condition are enabled.

    Args:
        condition_traits: A `list` of trait name strings from a condition.
        enabled_traits: A `list` of enabled trait names.

    Returns:
        A `bool`.
    """
    if not condition_traits:
        return True
    for trait in condition_traits:
        if trait not in enabled_traits:
            return False
    return True

def _new_target_dependency_condition_from_dump_json_map(dump_map):
    if dump_map == None:
        return None
    return _new_target_dependency_condition(
        platforms = dump_map.get("platformNames", default = []),
        traits = dump_map.get("traits", default = []),
    )

def _new_target_dependency_from_dump_json_map(dump_map, enabled_traits = None):
    if enabled_traits == None:
        enabled_traits = []

    by_name = None
    by_name_list = dump_map.get("byName")
    if by_name_list:
        condition = _new_target_dependency_condition_from_dump_json_map(
            by_name_list[1],
        )
        if condition and not _trait_condition_satisfied(condition.traits, enabled_traits):
            return None
        by_name = _new_by_name_reference(
            name = by_name_list[0],
            condition = condition,
        )

    product = None
    product_list = dump_map.get("product")
    if product_list:
        condition = _new_target_dependency_condition_from_dump_json_map(
            product_list[3],
        )
        if condition and not _trait_condition_satisfied(condition.traits, enabled_traits):
            return None
        product = _new_product_reference(
            product_name = product_list[0],
            # Per SPM code, a single name implies that the product,
            # package, and target all have the same name.
            dep_name = product_list[1] or product_list[0],
            condition = condition,
            # A product dependency is encoded as
            # [name, package, moduleAliases, condition].
            module_aliases = product_list[2] or {},
        )

    target = None
    target_list = dump_map.get("target")
    if target_list:
        condition = _new_target_dependency_condition_from_dump_json_map(
            target_list[1],
        )
        if condition and not _trait_condition_satisfied(condition.traits, enabled_traits):
            return None
        target = _new_target_reference(
            target_name = target_list[0],
            condition = condition,
        )

    return _new_target_dependency(
        by_name = by_name,
        product = product,
        target = target,
    )

def _implicit_xcprivacy_resources(declared_paths, xcprivacy_files):
    """Returns xcprivacy resources not covered by existing declarations.

    Args:
        declared_paths: A `list` of declared resource path strings.
        xcprivacy_files: A `list` of discovered xcprivacy path strings.

    Returns:
        A tuple (resources_to_add, resources_only) where resources_to_add
        is a `list` of resource structs and resources_only is True when
        declared_paths is empty and at least one file was added.
    """
    resources_to_add = []
    for p in xcprivacy_files:
        covered = [
            d
            for d in declared_paths
            if p == d or p.startswith(d + "/")
        ]
        if not covered:
            resources_to_add.append(_new_resource(
                path = p,
                rule = _new_resource_rule(copy = True),
            ))
    resources_only = len(declared_paths) == 0 and len(resources_to_add) > 0
    return resources_to_add, resources_only

def _new_target_from_json_maps(
        repository_ctx,
        dump_map,
        desc_map,
        product_memberships,
        pkg_path,
        collect_src_info,
        enabled_traits = None,
        hdr_dir_cache = None,
        tools_version = None):
    if enabled_traits == None:
        enabled_traits = []
    target_name = dump_map["name"]
    target_path = desc_map["path"]
    target_label = pkginfo_targets.bazel_label_from_parts(
        target_name = target_name,
        repo_name = "",
    )
    dependencies = [
        dep
        for dep in [
            _new_target_dependency_from_dump_json_map(d, enabled_traits)
            for d in dump_map["dependencies"]
        ]
        if dep != None
    ]
    clang_settings = _new_clang_settings_from_dump_json_list(
        dump_map["settings"],
        enabled_traits,
    )
    cxx_settings = _new_cxx_settings_from_dump_json_list(
        dump_map["settings"],
        enabled_traits,
    )
    swift_settings = _new_swift_settings_from_dump_json_list(
        dump_map["settings"],
        enabled_traits,
    )
    linker_settings = _new_linker_settings_from_dump_json_list(
        dump_map["settings"],
        enabled_traits,
    )
    exclude_paths = dump_map.get("exclude", default = [])

    # The description JSON should have a list with all of the resources with
    # their absolute paths.
    resources_set = sets.make([
        _new_resource_from_desc_map(r, pkg_path)
        for r in desc_map.get("resources", [])
    ])

    # Replace specific resource directories from the desc_map with a list of their contents
    resource_directories = [
        r
        for r in sets.to_list(resources_set)
        if _should_expand_resource(repository_ctx, r)
    ]
    for directory in resource_directories:
        sets.remove(resources_set, directory)

        resource_files = repository_files.list_files_under(
            repository_ctx,
            directory.path,
            exclude_paths = exclude_paths,
            exclude_directories = True,
        )

        for p in resource_files:
            res = _new_resource_from_discovered_resource(p)
            sets.insert(resources_set, res)

    artifact_download_info = None
    url = dump_map.get("url")
    if url != None:
        artifact_download_info = _new_artifact_download_info(
            url = url,
            checksum = dump_map.get("checksum"),
        )
    c99name = desc_map["c99name"]
    module_type = desc_map["module_type"]
    sources = desc_map["sources"]
    source_paths = dump_map.get("sources")
    public_hdrs_path = dump_map.get("publicHeadersPath")

    # Implicit xcprivacy bundling (swiftBuildFileTypes, tools-version 6.0+).
    implicit_xcprivacy = (
        collect_src_info and
        tools_version != None and
        semver.major_minor(tools_version) >= (6, 0) and
        module_type in (module_types.swift, module_types.clang)
    )

    swift_src_info = None
    clang_src_info = None
    objc_src_info = None
    implicit_xcprivacy_resources_only = False
    if not collect_src_info:
        # Do not collect any source info
        pass
    elif module_type == module_types.swift:
        swift_src_info = _new_swift_src_info_from_sources(
            repository_ctx,
            target_path,
            sources,
            exclude_paths = exclude_paths,
            implicit_xcprivacy = implicit_xcprivacy,
        )
        for p in swift_src_info.discovered_res_files:
            res = _new_resource_from_discovered_resource(p)
            sets.insert(resources_set, res)
        if swift_src_info.xcprivacy_files:
            declared = [r.path for r in sets.to_list(resources_set)]
            xcprivacy_to_add, is_only = _implicit_xcprivacy_resources(
                declared,
                swift_src_info.xcprivacy_files,
            )
            for r in xcprivacy_to_add:
                sets.insert(resources_set, r)
            implicit_xcprivacy_resources_only = (
                is_only and len(swift_src_info.discovered_res_files) == 0
            )

    elif module_type == module_types.clang:
        other_hdr_srch_paths = []
        if clang_settings != None:
            other_hdr_srch_paths.extend(clang_settings.hdr_srch_paths)
        if cxx_settings != None:
            other_hdr_srch_paths.extend(cxx_settings.hdr_srch_paths)
        defines = objc_files.target_defines(clang_settings, cxx_settings)
        clang_src_info = _new_clang_src_info_from_sources(
            repository_ctx = repository_ctx,
            pkg_path = pkg_path,
            c99name = c99name,
            target_path = target_path,
            source_paths = source_paths,
            public_hdrs_path = public_hdrs_path,
            exclude_paths = exclude_paths,
            other_hdr_srch_paths = other_hdr_srch_paths,
            hdr_dir_cache = hdr_dir_cache,
            implicit_xcprivacy = implicit_xcprivacy,
            defines = defines,
        )
        if clang_src_info.xcprivacy_files:
            declared = [r.path for r in sets.to_list(resources_set)]
            xcprivacy_to_add, _ = _implicit_xcprivacy_resources(
                declared,
                clang_src_info.xcprivacy_files,
            )
            for r in xcprivacy_to_add:
                sets.insert(resources_set, r)
        if objc_files.has_objc_srcs(sources):
            objc_src_info = _new_objc_src_info_from_sources(
                repository_ctx = repository_ctx,
                pkg_path = pkg_path,
                sources = clang_src_info.explicit_srcs + clang_src_info.hdrs,
                defines = defines,
            )

    elif module_type == module_types.system_library:
        # System libraries need clang_src_info to capture the modulemap
        # which may contain link declarations for system dependencies.
        # Unlike regular clang targets, system library targets have their
        # module.modulemap at the target root, not in a "public" subdirectory.
        abs_target_path = paths.normalize(paths.join(pkg_path, target_path))
        modulemap_path = paths.join(abs_target_path, "module.modulemap")
        if repository_files.path_exists(repository_ctx, modulemap_path):
            # Found the modulemap - create a minimal clang_src_info with just the modulemap
            relative_modulemap_path = paths.join(target_path, "module.modulemap")
            clang_src_info = _new_clang_src_info(
                modulemap_path = relative_modulemap_path,
            )
        else:
            # No modulemap found - fallback to standard discovery
            clang_src_info = _new_clang_src_info_from_sources(
                repository_ctx = repository_ctx,
                pkg_path = pkg_path,
                c99name = c99name,
                target_path = target_path,
                source_paths = source_paths,
                public_hdrs_path = public_hdrs_path,
                exclude_paths = exclude_paths,
                other_hdr_srch_paths = [],
                hdr_dir_cache = hdr_dir_cache,
            )

    return _new_target(
        name = target_name,
        type = dump_map["type"],
        c99name = c99name,
        module_type = module_type,
        path = target_path,
        label = target_label,
        # List of sources provided by SPM
        sources = sources,
        # Exclude paths specified by the Swift package manifest author.
        exclude_paths = exclude_paths,
        # Source paths specified by the Swift package manifest author.
        source_paths = source_paths,
        dependencies = dependencies,
        clang_settings = clang_settings,
        cxx_settings = cxx_settings,
        swift_settings = swift_settings,
        linker_settings = linker_settings,
        public_hdrs_path = public_hdrs_path,
        artifact_download_info = artifact_download_info,
        product_memberships = product_memberships,
        resources = sets.to_list(resources_set),
        swift_src_info = swift_src_info,
        clang_src_info = clang_src_info,
        objc_src_info = objc_src_info,
        implicit_xcprivacy_resources_only = implicit_xcprivacy_resources_only,
    )

def _should_expand_resource(repository_ctx, resource):
    path = resource.path

    if not repository_files.is_directory(repository_ctx, path):
        return False

    # xcassets and xcdatamodeld folders should be expanded in-place rather than copied directly.
    if path.endswith(".xcassets") or path.endswith(".xcdatamodeld"):
        return True

    return False

def _new_build_setting_condition_from_json(dump_map):
    if dump_map == None:
        return None
    return _new_build_setting_condition(
        platforms = dump_map.get("platformNames", []),
        configuration = dump_map.get("config"),
        traits = dump_map.get("traits", []),
    )

def _new_build_settings_from_json(dump_map, enabled_traits = None):
    if enabled_traits == None:
        enabled_traits = []

    # Example build setting
    #   {
    #     "condition" : {
    #       "platformNames" : [
    #         "ios",
    #         "tvos"
    #       ]
    #     },
    #     "kind" : {
    #       "linkedFramework" : {
    #         "_0" : "UIKit"
    #       }
    #     },
    #     "tool" : "linker"
    #   }
    # Maps to build setting values:
    #   _new_build_setting(
    #       kind = "linkedFramework",
    #       values = ["UIKit"],
    #       condition = _new_build_setting_condition(
    #           platforms = ["ios", "tvos"],
    #       ),
    #   )

    # Check trait condition before parsing the rest of the setting.
    # If the setting has trait conditions that are not satisfied, skip it.
    condition_map = dump_map.get("condition")
    if condition_map != None:
        condition_traits = condition_map.get("traits", [])
        if not _trait_condition_satisfied(condition_traits, enabled_traits):
            return []

    condition = _new_build_setting_condition_from_json(condition_map)
    kind_map = dump_map.get("kind")
    if kind_map == None:
        return []
    return [
        _new_build_setting(
            kind = build_setting_kind,
            # Some settings (e.g. unsafeFlags) are written as a list.
            values = lists.flatten(kind_type_values.values()),
            condition = condition,
        )
        for (build_setting_kind, kind_type_values) in kind_map.items()
    ]

def _new_clang_settings_from_dump_json_list(dump_list, enabled_traits = None):
    build_settings = []
    for setting in dump_list:
        if setting["tool"] != "c":
            continue
        build_settings.extend(_new_build_settings_from_json(setting, enabled_traits))
    return _new_clang_settings(build_settings)

def _new_cxx_settings_from_dump_json_list(dump_list, enabled_traits = None):
    build_settings = []
    for setting in dump_list:
        if setting["tool"] != "cxx":
            continue
        build_settings.extend(_new_build_settings_from_json(setting, enabled_traits))
    return _new_clang_settings(build_settings)

def _new_swift_settings_from_dump_json_list(dump_list, enabled_traits = None):
    build_settings = []
    for setting in dump_list:
        if setting["tool"] != "swift":
            continue
        build_settings.extend(_new_build_settings_from_json(setting, enabled_traits))
    return _new_swift_settings(build_settings)

def _new_linker_settings_from_dump_json_list(dump_list, enabled_traits = None):
    build_settings = []
    for setting in dump_list:
        if setting["tool"] != "linker":
            continue
        build_settings.extend(_new_build_settings_from_json(setting, enabled_traits))
    return _new_linker_settings(build_settings)

def _new_dependency_identity_to_name_map(dump_deps):
    result = {}
    for dep in dump_deps:
        identity_provider_list = (
            dep.get("sourceControl") or
            dep.get("fileSystem") or
            dep.get("registry")
        )
        if not identity_provider_list:
            continue
        identity_provider = identity_provider_list[0]
        identity = identity_provider["identity"]

        # If a dependency has been given a name in the manifest, use it.
        # Otherwise, match on the identity.
        name = identity_provider.get(
            "nameForTargetDependencyResolutionOnly",
            default = identity,
        )
        result[identity] = name
    return result

def _new_from_parsed_json(
        repository_ctx,
        dump_manifest,
        desc_manifest,
        collect_src_info,
        resolved_pkg_map = None):
    """Returns the package information from the provided Swift package JSON \
    structures.

    Args:
        repository_ctx: A `repository_ctx`.
        dump_manifest: A `dict` representing the parsed JSON from `swift
            package dump-package`.
        desc_manifest: A `dict` representing the parsed JSON from `swift
            package describe`.
        resolved_pkg_map: Optional. A `dict` of representing the
            `Package.resolved` JSON.
        collect_src_info: A `bool` specifying whether source information
            should be collected for the package.

    Returns:
        A `struct` representing the package information as returned by
        `pkginfos.new()`.
    """
    tools_version = dump_manifest["toolsVersion"]["_version"]
    platforms = [
        _new_platform(name = pl["platformName"], version = pl["version"])
        for pl in dump_manifest["platforms"]
    ]
    package_language_mode = _package_language_mode(dump_manifest)
    dep_names_by_id = _new_dependency_identity_to_name_map(
        dump_manifest["dependencies"],
    )
    resolved_deps_by_id = {}
    if resolved_pkg_map:
        pins = resolved_pkg_map.get("pins", [])
        resolved_deps_by_id = {pin["identity"]: pin for pin in pins}

    dependencies = [
        _new_dependency_from_desc_json_map(
            dep_names_by_id,
            dep_map,
            resolved_dep_map = resolved_deps_by_id.get(dep_map["identity"]),
        )
        for dep_map in desc_manifest["dependencies"]
    ]

    # Use the dump JSON to populate the products. This will avoid inclusion of
    # phantom products.
    products = [
        _new_product_from_desc_json_map(prd_map)
        for prd_map in dump_manifest["products"]
    ]

    desc_targets_by_name = {
        target_map["name"]: target_map
        for target_map in desc_manifest["targets"]
    }

    enabled_traits = _enabled_traits_from_dump_manifest(dump_manifest)

    pkg_path = desc_manifest["path"]

    # Targets of a package often share header search paths; list each once.
    hdr_dir_cache = {}
    targets = []
    for target_map in dump_manifest["targets"]:
        tname = target_map["name"]
        tdesc_map = desc_targets_by_name[tname]

        # Use the product_memberships from the desc_map, but only include
        # product names that actually exist in the dump products list. The
        # product_memberships from the desc JSON includes product inclusion that
        # we cannot determine using the conservative dump JSON.
        product_memberships = [
            prod_name
            for prod_name in tdesc_map.get("product_memberships", [])
            if lists.contains(products, lambda p: p.name == prod_name)
        ]
        target = _new_target_from_json_maps(
            repository_ctx = repository_ctx,
            dump_map = target_map,
            desc_map = tdesc_map,
            product_memberships = product_memberships,
            pkg_path = pkg_path,
            collect_src_info = collect_src_info,
            enabled_traits = enabled_traits,
            hdr_dir_cache = hdr_dir_cache,
            tools_version = tools_version,
        )
        targets.append(target)

    url = None
    version = None
    expose_build_targets = False
    if hasattr(repository_ctx, "attr"):
        # We only want to try to collect url and version when called from
        # `swift_package`
        url = getattr(repository_ctx.attr, "remote", None)
        version = getattr(
            repository_ctx.attr,
            "version",
            getattr(repository_ctx.attr, "commit", None),
        )
        expose_build_targets = getattr(
            repository_ctx.attr,
            "publicly_expose_all_targets",
            False,
        )

    return _new(
        name = dump_manifest["name"],
        path = pkg_path,
        default_localization = desc_manifest.get(
            "default_localization",
            _DEFAULT_LOCALIZATION,
        ),
        tools_version = tools_version,
        platforms = platforms,
        dependencies = dependencies,
        products = products,
        targets = targets,
        language_mode = package_language_mode,
        url = url,
        version = version,
        expose_build_targets = expose_build_targets,
        c_language_standard = dump_manifest.get("cLanguageStandard"),
        cxx_language_standard = dump_manifest.get("cxxLanguageStandard"),
        enabled_traits = enabled_traits,
    )

def _package_language_mode(dump_map):
    """Returns the default Swift language mode to use for targets in the \
    package that don't spefify their own explicit language mode.

    Logic based on rules outline at \
    https://www.swift.org/migration/documentation/swift-6-concurrency-migration-guide/swift6mode/#Package-manifest

    Args:
        dump_map: A `dict` representing the parsed JSON from `swift
            package dump-package`.

    Returns:
        A `string` representing the computed default Swift language mode for
        the package.
    """

    # Use explict swiftLanguageVersions if defined
    explicit_versions = dump_map["swiftLanguageVersions"]
    if explicit_versions:
        sorted_versions = sorted(explicit_versions, key = semver.major_minor)
        return sorted_versions[-1]

    # Fall back to using swift tools major verion
    tools_version = dump_map["toolsVersion"]["_version"]
    if tools_version:
        tools_version_components = tools_version.split(".")
        tools_version_major = tools_version_components[0]
        return tools_version_major

    return None

# MARK: - Swift Package

def _new(
        name,
        path,
        default_localization = _DEFAULT_LOCALIZATION,
        tools_version = None,
        platforms = [],
        dependencies = [],
        products = [],
        targets = [],
        language_mode = None,
        url = None,
        version = None,
        expose_build_targets = False,
        c_language_standard = None,
        cxx_language_standard = None,
        enabled_traits = None):
    """Returns a `struct` representing information about a Swift package.

    Args:
        name: The name of the Swift package (`string`).
        path: The path to the Swift package (`string`).
        default_localization: Optional. The default localization region.
        tools_version: Optional. The semantic version for Swift from which the
            package was created (`string`).
        platforms: A `list` of platform structs as created by
            `pkginfos.new_platform()`.
        dependencies: A `list` of external depdency structs as created by
            `pkginfos.new_dependency()`.
        products: A `list` of product structs as created by
            `pkginfos.new_product()`.
        targets: A `list` of target structs as created by
            `pkginfos.new_target()`.
        language_mode: Opional. The language mode to use within the package if
            targets don't specify their own language mode (`string`).
        url: Optional. The url of the package (`string`).
        version: Optional. The semantic version of the package (`string`).
        expose_build_targets: Optional. Defaults to False. A boolean that specifies whether to expose
            the package's internal build targets.
        c_language_standard: Optional. The c language standard (e.g. `c99`,
            `gnu99`, `c11`).
        cxx_language_standard: Optional. The c++ language standard (e.g.
            `c++11`, `c++20`).
        enabled_traits: Optional. A `list` of enabled trait names for this
            package.

    Returns:
        A `struct` representing information about a Swift package.
    """
    if enabled_traits == None:
        enabled_traits = []
    return struct(
        name = name,
        path = path,
        default_localization = default_localization,
        tools_version = tools_version,
        platforms = platforms,
        dependencies = dependencies,
        products = products,
        targets = targets,
        language_mode = language_mode,
        url = url,
        version = version,
        expose_build_targets = expose_build_targets,
        c_language_standard = c_language_standard,
        cxx_language_standard = cxx_language_standard,
        enabled_traits = enabled_traits,
    )

# MARK: - Platform

def _new_platform(name, version):
    """Creates a `struct` with information about a platform.

    Args:
        name: The name of the platform (`string`).
        version: The minimum version for the platorm (`string`).

    Returns:
        A `struct` representing a Swift package platform.
    """
    return struct(
        name = spm_platforms.normalize(name),
        version = version,
    )

# MARK: - External Dependency

def _new_dependency(
        identity,
        name,
        source_control = None,
        file_system = None,
        registry = None):
    """Creates a `struct` representing an external dependency for a Swift \
    package.

    Args:
        identity: The identifier for the external depdendency (`string`).
        name: The name used for package reference resolution (`string`).
        source_control: Optional. A `struct` as returned by
            `pkginfos.new_source_control()`. If present, it identifies the
            dependency as being loaded from a source control system.
        file_system: Optional. A `struct` as returned by
            `pkginfos.new_file_system()`. If present, it identifies the
            dependency as being loaded from a local file system.
        registry: Optional. A `struct` as returned by
            `pkginfos.new_registry()`. If present, it identifies the
            dependency as being loaded from a Swift package registry.

    Returns:
        A `struct` representing an external dependency.
    """

    return struct(
        identity = identity,
        name = pkginfo_dependencies.normalize_name(name),
        source_control = source_control,
        file_system = file_system,
        registry = registry,
    )

def _new_source_control(pin):
    """Create a `struct` representing source control info for a dependency.

    Args:
        pin: A `struct` as returned by `pkginfos.new_pin()`.

    Returns:
        A `struct` representing source control info for a dependency.
    """
    if not pin:
        return None

    return struct(
        pin = pin,
    )

def _new_pin(identity, kind, location, state):
    """Create a `struct` representing the pin for a resolved Swift package \
    (i.e., remote, sourceControl).

    Args:
        identity: The identity for the dependency as a `string`.
        kind: The kind as a `string` (e.g., `remoteSourceControl`).
        location:  The URL as a `string`.
        state: The state `struct` as returned by `pkginfos.new_pin_state()`.

    Returns:
        A `struct` representing the pin for a resolved Swift package.
    """
    return struct(
        identity = identity,
        kind = kind,
        location = location,
        state = state,
    )

def _new_pin_state(revision, version = None):
    """Create a `struct` representing the state for a pin.

    `revision` is not provided for Swift package registry pins.
    `version` is not provided for git ref pins.

    Args:
        revision: Optional. The commit hash as a `string`.
        version: Optional. The version string for the commit as a `string`.

    Returns:
        A `struct` representing a pin state.
    """
    return struct(
        revision = revision,
        version = version,
    )

def _new_file_system(path):
    """Create a `struct` representing fileSystem dependency (i.e., local Swift package).

    Args:
        path: The path to the Swift package as a `string`.

    Returns:
        A `struct` representing a fileSystem dependency.
    """
    return struct(
        path = path,
    )

def _new_registry(pin):
    """Create a `struct` representing a registry dependency.

    Args:
        pin: A `struct` as returned by `pkginfos.new_pin()`.

    Returns:
        A `struct` representing a registry dependency.
    """
    if not pin:
        return None

    return struct(
        pin = pin,
    )

def _new_dependency_requirement(ranges = None):
    """Creates a `struct` representing the requirements for an external \
    dependency.

    Args:
        ranges: Optional. A `list` of version range `struct` values as returned
            by `pkginfos.new_version_range()`.

    Returns:
        A `struct` representing the requirements for an external dependency.
    """
    if ranges == None:
        fail("""\
A depdendency requirement must have one of the following: `ranges`.\
""")
    return struct(
        ranges = ranges,
    )

def _new_version_range(lower, upper):
    """Creates a `struct` representing a version range.

    Args:
        lower: The minimum semantic version (`string`).
        upper: The non-inclusive maximum semantic version (`string`).

    Returns:
        A `struct` representing a version range.
    """
    return struct(
        lower = lower,
        upper = upper,
    )

# MARK: - Product

def _new_product_type(executable = False, library = None, plugin = False, macro = False):
    """Creates a product type.

    Args:
        executable: A `bool` specifying whether the product is an executable.
        library: A `struct` as returned by `pkginfos.new_library_type`.
        plugin: A `bool` specifying whether the product is a plugin.
        macro: A `bool` speckfying whether the product is a macro.

    Returns:
        A `struct` representing a product type.
    """
    is_executable = executable
    is_library = (library != None)
    is_plugin = plugin
    is_macro = macro
    type_bools = [is_executable, is_library, is_plugin, is_macro]
    true_cnt = 0
    for bt in type_bools:
        if bt:
            true_cnt = true_cnt + 1
    if true_cnt == 0:
        fail("A product type must be one of the following: executable, library, plugin, macro.")
    elif true_cnt > 1:
        fail("Multiple args provided to `pkginfos.new_product_type`.")

    return struct(
        executable = executable,
        library = library,
        # Type boolean values
        is_executable = is_executable,
        is_library = is_library,
        is_plugin = is_plugin,
        is_macro = is_macro,
    )

def _new_library_type(kind):
    """Creates a library type as expected by `pkginfos.new_product_type`.

    Args:
        kind: The kind of library. Must be one of `library_type_kinds`.

    Returns:
        A `struct` representing a library type.
    """
    validations.in_list(
        library_type_kinds.all_values,
        kind,
        "Invalid library type kind. kind:",
    )
    return struct(
        kind = kind,
    )

def _new_product(name, type, targets):
    """Creates a product.

    Args:
        name: The name of the product as a `string`.
        type: A `struct` as returned by `pkginfos.new_product_type`.
        targets: A `list` of target names (`string`).

    Returns:
        A `struct` representing a product.
    """
    return struct(
        name = name,
        type = type,
        targets = targets,
    )

# MARK: - Dependency References

def _new_target_dependency_condition(platforms = [], traits = []):
    """Create a target dependency condition.

    A condition may contain only traits (no platforms).  In that case a
    non-None struct with an empty ``platforms`` list is returned.
    Callers such as ``bzl_selects.new_from_target_dependency_condition``
    handle this by treating an empty platform list as unconditional,
    since trait filtering has already been applied upstream in pkginfos.

    Args:
        platforms: Optional. A `list` of platform names as `string` values.
        traits: Optional. A `list` of trait names as `string` values.

    Returns:
        A `struct` representing a target dependency condition, or ``None``
        if both platforms and traits are empty.
    """
    if len(platforms) == 0 and len(traits) == 0:
        return None
    return struct(
        platforms = platforms,
        traits = traits,
    )

def _new_product_reference(product_name, dep_name, condition = None, module_aliases = {}):
    """Creates a product reference.

    Args:
        product_name: The name of the product (`string`).
        dep_name: The name of the external dependency (`string`).
        condition: Optional. A `struct` as returned by
            `pkginfos.new_target_dependency_condition`.
        module_aliases: Optional. A `dict` mapping original module names in
            the product to replacement module names (SE-0339).

    Returns:
        A `struct` representing a product reference.
    """
    return struct(
        product_name = product_name,
        dep_name = dep_name,
        condition = condition,
        module_aliases = module_aliases,
    )

def _new_by_name_reference(name, condition = None):
    """Creates a by-name reference.

    Args:
        name: The name of a target or product (`string`).
        condition: Optional. A `struct` as returned by
            `pkginfos.new_target_dependency_condition`.

    Returns:
        A `struct` representing a by-name reference.
    """
    return struct(
        name = name,
        condition = condition,
    )

def _new_target_reference(target_name, condition = None):
    """Creates a target reference.

    Args:
        target_name: The name of a target (`string`).
        condition: Optional. A `struct` as returned by
            `pkginfos.new_target_dependency_condition`.

    Returns:
        A `struct` representing a target reference.
    """
    return struct(
        target_name = target_name,
        condition = condition,
    )

def _new_target_dependency(by_name = None, product = None, target = None):
    """Creates a target dependency.

    Args:
        by_name: A `struct` as returned by
            `pkginfos.new_by_name_reference()`.
        product: A `struct` as returned by
            `pkginfos.new_product_reference()`.
        target: A `struct` as returned by
            `pkginfos.new_target_reference()`.

    Returns:
        A `struct` representing a target dependency.
    """
    if by_name == None and product == None and target == None:
        fail("""\
A target dependency must have one of the following: `by_name`, `product`, `target`.\
""")
    return struct(
        by_name = by_name,
        product = product,
        target = target,
    )

# MARK: - Swift Source Info

def _new_swift_src_info_from_sources(
        repository_ctx,
        target_path,
        sources,
        exclude_paths = [],
        implicit_xcprivacy = False):
    # Check for any @objc directives in the source files
    has_objc_directive = False
    for src in sources:
        path = paths.join(target_path, src)
        contents = repository_ctx.read(path)
        if swift_files.has_objc_directive(contents):
            has_objc_directive = True
        if has_objc_directive:
            break

    # Find auto-discoverable resources and (optionally) xcprivacy files.
    all_target_files = repository_files.list_files_under(
        repository_ctx,
        target_path,
        exclude_paths = exclude_paths,
        exclude_directories = True,
    )
    discovered_res_files = [
        f
        for f in all_target_files
        if resource_files.is_auto_discovered_resource(f)
    ]
    xcprivacy_files = []
    if implicit_xcprivacy:
        xcprivacy_files = [
            f
            for f in all_target_files
            if resource_files.is_xcprivacy(f)
        ]

    return _new_swift_src_info(
        has_objc_directive = has_objc_directive,
        discovered_res_files = discovered_res_files,
        xcprivacy_files = xcprivacy_files,
    )

def _new_swift_src_info(
        has_objc_directive = False,
        discovered_res_files = [],
        xcprivacy_files = []):
    return struct(
        has_objc_directive = has_objc_directive,
        discovered_res_files = discovered_res_files,
        xcprivacy_files = xcprivacy_files,
    )

# MARK: - Clang Source Info

def _detect_frameworks_from_sources(repository_ctx, srcs, defines = {}):
    """Detect Apple frameworks from #include <Framework/Header.h> patterns in \
    C source files, outside the branches the target's `defines` switch off."""
    frameworks_set = sets.make()

    for src in srcs:
        # Only scan C/C++/ObjC source and header files
        if not clang_files.is_framework_scan_file(src):
            continue

        # Read the file and look for framework includes
        content = repository_ctx.read(src)
        lines = objc_files.active_lines(content, defines)
        for line in lines:
            line = line.strip()

            # Look for #include <Framework/Header.h> or
            # #import <Framework/Header.h>
            if not line.startswith("#include") and \
               not line.startswith("#import"):
                continue

            # Extract the include path
            if "<" in line and ">" in line:
                start = line.index("<") + 1
                end = line.index(">")
                include_path = line[start:end]

                # Check if it's a framework include (has a slash)
                if "/" in include_path:
                    framework = include_path.split("/")[0]

                    # Check if it's a known Apple framework
                    if sets.contains(apple_builtin.frameworks.all, framework):
                        sets.insert(frameworks_set, framework)

    return sorted(sets.to_list(frameworks_set))

def _hdr_paths_under(repository_ctx, abs_dir, pkg_path, cache = None):
    """Returns header files under `abs_dir`, relative to `pkg_path`.

    Returns an empty list if `abs_dir` does not exist.

    Args:
        repository_ctx: The repository context.
        abs_dir: Absolute path to the directory to search.
        pkg_path: Package root used to relativize the results.
        cache: Optional `dict` shared across calls for the same package; avoids
            repeated `test -e` and `find` processes for the same directory.

    Returns:
        A `list` of relative header paths, or an empty list.
    """
    key = (abs_dir, pkg_path)
    if cache != None and key in cache:
        return cache[key]
    result = []
    if repository_files.path_exists(repository_ctx, abs_dir):
        result = [
            clang_files.relativize(hp, pkg_path)
            for hp in repository_files.list_files_under(repository_ctx, abs_dir)
            if clang_files.is_hdr(hp)
        ]
    if cache != None:
        cache[key] = result
    return result

def _new_clang_src_info_from_sources(
        repository_ctx,
        pkg_path,
        c99name,
        target_path,
        source_paths,
        public_hdrs_path,
        exclude_paths,
        other_hdr_srch_paths = [],
        hdr_dir_cache = None,
        implicit_xcprivacy = False,
        defines = {}):
    # Absolute path to the target. This is typically used for filesystem
    # actions, not for values added to the cc_library or objc_library.
    abs_target_path = paths.normalize(
        paths.join(pkg_path, target_path),
    )

    # If no explicit public headers path is specified, default to "include"
    # if it exists. This matches Swift Package Manager's behavior for C targets.
    # Also remove any exclude patterns that would exclude the include directory,
    # since SPM doesn't exclude public headers even if they're in the exclude list.
    if public_hdrs_path == None:
        default_include_path = paths.normalize(
            paths.join(abs_target_path, "include"),
        )
        if repository_files.is_directory(repository_ctx, default_include_path):
            public_hdrs_path = "include"

            # Remove any exclude paths that start with "include/"
            exclude_paths = [
                ep
                for ep in exclude_paths
                if not ep.startswith("include/") and ep != "include"
            ]

    public_includes = []
    if public_hdrs_path != None:
        public_includes.append(
            paths.normalize(paths.join(abs_target_path, public_hdrs_path)),
        )

    # If the Swift package manifest has explicit source paths, respect them.
    # Otherwise, use all of the source files under the target path.
    if source_paths != None:
        src_paths = [
            paths.normalize(paths.join(abs_target_path, sp))
            for sp in source_paths
        ]
        src_paths = sets.to_list(sets.make(src_paths))
    else:
        src_paths = [abs_target_path]

    def _format_exclude_path(ep):
        abs_path = paths.normalize(paths.join(abs_target_path, ep))
        if repository_files.is_directory(repository_ctx, abs_path):
            # The trailing slash tells repository_files.list_files_under() to
            # exclude any files that start with the path.
            abs_path += "/"
        return abs_path

    abs_exclude_paths = [
        _format_exclude_path(ep)
        for ep in exclude_paths
    ]

    # Get a list of all of the source files
    all_srcs = []
    excluded_textual_srcs = []
    for sp in src_paths:
        all_srcs.extend(repository_files.list_files_under(
            repository_ctx,
            sp,
            exclude_paths = abs_exclude_paths,
        ))

    # Explicit public include directories may be broader than the target's
    # source paths. For example, Yoga uses `path = "."`, `sources = ["yoga"]`,
    # and `publicHeadersPath = "."`. In that case, the package root must be
    # searched for public headers and module maps without compiling unrelated C
    # files under directories such as `javascript`.
    if source_paths != None:
        for pi in public_includes:
            for scan_path in clang_files.public_include_file_scan_paths(repository_ctx, pi, src_paths):
                all_srcs.extend([
                    f
                    for f in repository_files.list_files_under(
                        repository_ctx,
                        scan_path,
                        exclude_paths = abs_exclude_paths,
                    )
                    if clang_files.is_public_include_file(f)
                ])

    # SPM's exclude list only excludes files from being compiled as sources,
    # but excluded files, whether listed individually or inside an excluded
    # directory, can still be #included by other sources. Add the ones that
    # can be #included (see `clang_files.is_includable_excluded_file`) to
    # all_srcs so they can be discovered and added to the BUILD file.
    # C-family source files are kept as textual headers: they are not
    # compiled, but other sources may #include them. Excluded files outside
    # of the target's source paths and public include directories are not
    # part of the target, so they are ignored.
    target_file_paths = src_paths + public_includes

    def _is_target_file(f):
        for tfp in target_file_paths:
            if clang_files.is_under_path(f, tfp):
                return True
        return False

    def _add_excluded_file(f):
        if not _is_target_file(f):
            return
        if clang_files.is_includable_excluded_file(f):
            all_srcs.append(f)
        elif clang_files.is_c_family_src(f):
            excluded_textual_srcs.append(f)

    for ep in exclude_paths:
        abs_exclude_path = paths.normalize(paths.join(abs_target_path, ep))
        if repository_files.is_directory(repository_ctx, abs_exclude_path):
            # Get all files in the excluded directory
            excluded_files = repository_files.list_files_under(
                repository_ctx,
                abs_exclude_path,
                exclude_paths = [],
            )
            for f in excluded_files:
                _add_excluded_file(f)
        elif repository_files.path_exists(repository_ctx, abs_exclude_path):
            # A module map that is excluded by name must not become the
            # target's module map.
            if not clang_files.is_modulemap(abs_exclude_path):
                _add_excluded_file(abs_exclude_path)

    # Organize the source files
    # Be sure that the all_srcs and the public_includes that are passed to
    # `collect_files` are all absolute paths.  The relative_to option will
    # ensure that the output values are relative to the package path.
    organized_files = clang_files.collect_files(
        repository_ctx,
        all_srcs,
        c99name,
        public_includes = [
            paths.normalize(paths.join(pkg_path, pi))
            for pi in public_includes
        ],
        relative_to = pkg_path,
    )

    # The `cc_library` rule compiles each source file (.c, .cc) separately only providing the
    # headers. There are some clang modules (e.g.,
    # https://github.com/soto-project/soto-core/tree/main/Sources/CSotoExpat) that include
    # non-header files (e.g. `#include "xmltok_impl.c"`). The ensure that all of the files are
    # present for compilation, we add any non-header source files to the `textual_hdrs`.
    # Related to GH252.
    # Dedup because the same file can be listed in more than one exclude entry.
    textual_hdrs = sorted(sets.to_list(sets.make(
        organized_files.textual_hdrs + [
            clang_files.relativize(p, pkg_path)
            for p in excluded_textual_srcs
        ],
    )))
    hdrs = []
    srcs = []
    explicit_srcs = []
    public_includes = organized_files.public_includes
    private_includes = organized_files.private_includes
    if len(organized_files.srcs) > 0:
        explicit_srcs.extend(organized_files.srcs)
        srcs.extend(organized_files.srcs)
    if len(organized_files.hdrs) > 0:
        hdrs.extend(organized_files.hdrs)

    # Look for header files that are not under the target path
    extra_hdr_dirs = []
    extra_hdr_dirs.extend(lists.flatten([
        [paths.join(target_path, path) for path in bs.values]
        for bs in other_hdr_srch_paths
    ]))
    if target_path != ".":
        for pi in private_includes:
            normalized_pi = paths.normalize(pi)
            if clang_files.is_under_path(normalized_pi, target_path):
                continue
            extra_hdr_dirs.append(normalized_pi)

    for ehd in extra_hdr_dirs:
        abs_ehd = paths.normalize(paths.join(pkg_path, ehd))
        srcs.extend(_hdr_paths_under(
            repository_ctx,
            abs_ehd,
            pkg_path,
            hdr_dir_cache,
        ))

    # Remove any hdrs from the srcs
    srcs_set = sets.make(srcs)
    explicit_srcs_set = sets.make(explicit_srcs)
    hdrs_set = sets.make(hdrs)
    srcs_set = sets.difference(srcs_set, hdrs_set)
    hdrs = sets.to_list(hdrs_set)
    srcs = sets.to_list(srcs_set)
    explicit_srcs = sets.to_list(explicit_srcs_set)

    # GH1290: Can I remove explicit_srcs? I believe that it is obsolete.

    # Detect Apple frameworks used by C source files
    frameworks = _detect_frameworks_from_sources(
        repository_ctx,
        all_srcs,
        defines,
    )

    xcprivacy_files = []
    if implicit_xcprivacy:
        if source_paths == None:
            # all_srcs covers the full target dir; reuse it.
            xcprivacy_files = [
                clang_files.relativize(f, pkg_path)
                for f in all_srcs
                if resource_files.is_xcprivacy(f)
            ]
        else:
            # source_paths restricts the walk; xcprivacy may be elsewhere.
            xcprivacy_files = repository_files.list_files_under(
                repository_ctx,
                target_path,
                by_name = "*.xcprivacy",
                exclude_paths = exclude_paths,
            )

    return _new_clang_src_info(
        srcs = srcs,
        explicit_srcs = explicit_srcs,
        hdrs = hdrs,
        textual_hdrs = textual_hdrs,
        public_includes = public_includes,
        private_includes = private_includes,
        module_name = organized_files.module_name,
        modulemap_path = organized_files.modulemap,
        frameworks = frameworks,
        xcprivacy_files = xcprivacy_files,
    )

def _new_clang_src_info(
        srcs = [],
        explicit_srcs = [],
        hdrs = [],
        textual_hdrs = [],
        public_includes = [],
        private_includes = [],
        module_name = None,
        modulemap_path = None,
        frameworks = [],
        xcprivacy_files = []):
    return struct(
        organized_srcs = clang_files.organize_srcs(srcs),
        explicit_srcs = explicit_srcs,
        hdrs = hdrs,
        textual_hdrs = textual_hdrs,
        public_includes = public_includes,
        private_includes = private_includes,
        module_name = module_name,
        modulemap_path = modulemap_path,
        frameworks = frameworks,
        xcprivacy_files = xcprivacy_files,
    )

# MARK: - Objc Source Info

def _new_objc_src_info_from_sources(
        repository_ctx,
        pkg_path,
        sources,
        defines = {}):
    srcs = lists.map(sources, lambda s: paths.join(pkg_path, s))
    src_info = objc_files.collect_src_info(
        repository_ctx = repository_ctx,
        root_path = pkg_path,
        srcs = srcs,
        defines = defines,
    )

    return _new_objc_src_info(
        builtin_frameworks = src_info.frameworks,
    )

def _new_objc_src_info(builtin_frameworks = []):
    return struct(
        builtin_frameworks = builtin_frameworks,
    )

# MARK: - Target

def _new_target(
        name,
        type,
        c99name,
        module_type,
        path,
        sources,
        dependencies,
        label = None,
        repo_name = None,
        exclude_paths = [],
        source_paths = None,
        clang_settings = None,
        cxx_settings = None,
        swift_settings = None,
        linker_settings = None,
        public_hdrs_path = None,
        artifact_download_info = None,
        product_memberships = [],
        resources = [],
        swift_src_info = None,
        clang_src_info = None,
        objc_src_info = None,
        implicit_xcprivacy_resources_only = False):
    """Creates a target.

    Args:
        name: The name of the target (`string`).
        type: The type of target (`string`).
        c99name: The C name for the target (`string`).
        module_type: The module type (`string`).
        path: The path to the Swift package (`string`).
        sources: A `list` of the source files (`string`) in the module relative
            to the `path`.
        dependencies: A `list` of target dependency values as returned by
            `pkginfos.new_target_dependency()`.
        label: Optional. The Bazel label `struct` for the target as returned by
            `bazel_labels.new`. Either this or `repo_name` needs to be
            specified.
        repo_name: Optional. The repository name as a `string`. Either this or
            `label` need to be speicified.
        exclude_paths: Optional. A `list` of paths that should be excluded as
            specified by the Swift package manifest author.
        source_paths: Optional. A `list` of paths (`string` values) specified by
            the Swift package manfiest author.
        clang_settings: Optional. A `struct` as returned by
            `pkginfos.new_clang_settings`.
        cxx_settings: Optional. A `struct` as returned by
            `pkginfos.new_clang_settings`.
        swift_settings: Optional. A `struct` as returned by
            `pkginfos.new_swift_settings`.
        linker_settings: Optional. A `struct` as returned by
            `pkginfos.new_linker_settings`.
        public_hdrs_path: Optional. A `string`.
        artifact_download_info: Optional. A `struct` as returned by
            `pkginfos.new_artifact_download_info`.
        product_memberships: Optional. A `list` of product names that this
            target is referenced by.
        resources: Optional. A `list` of resource `struct` values as returned
            by `pkginfos.new_resource`.
        swift_src_info: Optional. A `struct` as returned by
            `pkginfos.new_swift_src_info`. If the target is a Swift target,
            this will not be `None`.
        clang_src_info: Optional. A `struct` as returned by
            `pkginfos.new_clang_src_info`. If the target is a clang target,
            this will not be `None`.
        objc_src_info: Optional. A `struct` as returned by
            `pkginfos.new_objc_src_info`. If the target is an Objc target,
            this will not be `None`.
        implicit_xcprivacy_resources_only: Optional. `True` when every
            resource was auto-discovered as an implicit `.xcprivacy` file
            (tools-version 6.0+) and no other resources exist. Used to
            suppress the `Bundle.module` accessor on non-Apple platforms.

    Returns:
        A `struct` representing a target in a Swift package.
    """
    validations.in_list(
        target_types.all_values,
        type,
        "Unrecognized target type. type:",
    )
    validations.in_list(
        module_types.all_values,
        module_type,
        "Unrecognized module type. type:",
    )

    # NOTE: We are explicitly not normalizing the exclude_paths. The inclusion
    # of a trailing slash can be critical when the exclude logic is applied.
    normalized_src_paths = None
    if source_paths != None:
        normalized_src_paths = [
            sp[:-1] if sp.endswith("/") else sp
            for sp in source_paths
        ]
    if label == None and repo_name == None:
        fail("Need to specify `label` or `repo_name`.")
    if label == None:
        label = pkginfo_targets.bazel_label_from_parts(
            target_name = name,
            repo_name = repo_name,
        )
    return struct(
        name = name,
        type = type,
        c99name = c99name,
        module_type = module_type,
        path = path,
        sources = sources,
        dependencies = dependencies,
        label = label,
        exclude_paths = exclude_paths,
        source_paths = normalized_src_paths,
        clang_settings = clang_settings,
        cxx_settings = cxx_settings,
        swift_settings = swift_settings,
        linker_settings = linker_settings,
        public_hdrs_path = public_hdrs_path,
        artifact_download_info = artifact_download_info,
        product_memberships = product_memberships,
        resources = resources,
        swift_src_info = swift_src_info,
        clang_src_info = clang_src_info,
        objc_src_info = objc_src_info,
        implicit_xcprivacy_resources_only = implicit_xcprivacy_resources_only,
    )

# MARK: - Build Settings

def _new_build_setting_condition(platforms = [], configuration = None, traits = []):
    """Create a build setting condition.

    Args:
        platforms: Optional. A `list` of platform names as `string` values.
        configuration: Optional. The name of an SPM configuration as a `string`
            value.
        traits: Optional. A `list` of trait names as `string` values.

    Returns:
        A `struct` representing build setting condition.
    """
    if platforms == [] and configuration == None and traits == []:
        return None

    platforms = spm_platforms.supported(platforms)
    if configuration != None:
        validations.in_list(
            spm_configurations.all_values,
            configuration,
            "Unrecognized configuration. configuration:",
        )

    return struct(
        platforms = platforms,
        configuration = configuration,
        traits = traits,
    )

def _new_build_setting(kind, values, condition = None):
    """Create a build setting data struct.

    Args:
        kind: The name of the build setting as a `string`.
        values: The value for the build setting as a `list`.
        condition: Optional. A `struct` as returned by
            `pkginfos.new_build_setting_condition`.

    Returns:
        A `struct` representing a build setting.
    """
    return struct(
        kind = kind,
        values = values,
        condition = condition,
    )

def _new_clang_settings(build_settings):
    """Create a clang/cxx setting data struct.

    Args:
        build_settings: A `list` of `struct` values as returned by
            `pkginfos.new_build_setting`.

    Returns:
        A `struct` representing the clang settings.
    """
    defines = []
    hdr_srch_paths = []
    unsafe_flags = []
    for bs in build_settings:
        if bs.kind == build_setting_kinds.define:
            defines.append(bs)
        elif bs.kind == build_setting_kinds.header_search_path:
            hdr_srch_paths.append(bs)
        elif bs.kind == build_setting_kinds.unsafe_flags:
            unsafe_flags.append(bs)
        else:
            # We do not recognize the setting.
            pass
    if len(defines) == 0 and \
       len(hdr_srch_paths) == 0 and \
       len(unsafe_flags) == 0:
        return None
    return struct(
        defines = defines,
        hdr_srch_paths = hdr_srch_paths,
        unsafe_flags = unsafe_flags,
    )

def _new_swift_settings(build_settings):
    """Create a Swift setting data struct.

    Args:
        build_settings: A `list` of `struct` values as returned by
            `pkginfos.new_build_setting`.

    Returns:
        A `struct` representing the Swift settings.
    """
    defines = []
    unsafe_flags = []
    language_modes = []
    experimental_features = []
    upcoming_features = []
    for bs in build_settings:
        if bs.kind == build_setting_kinds.define:
            defines.append(bs)
        elif bs.kind == build_setting_kinds.unsafe_flags:
            unsafe_flags.append(bs)
        elif bs.kind == build_setting_kinds.language_modes:
            language_modes.append(bs)
        elif bs.kind == build_setting_kinds.experimental_features:
            experimental_features.append(bs)
        elif bs.kind == build_setting_kinds.upcoming_features:
            upcoming_features.append(bs)
        else:
            # We do not recognize the setting.
            pass
    if len(defines) == 0 and \
       len(unsafe_flags) == 0 and \
       len(language_modes) == 0 and \
       len(experimental_features) == 0 and \
       len(upcoming_features) == 0:
        return None
    return struct(
        defines = defines,
        unsafe_flags = unsafe_flags,
        language_modes = language_modes,
        experimental_features = experimental_features,
        upcoming_features = upcoming_features,
    )

def _new_linker_settings(build_settings):
    """Create a linker setting data struct.

    Args:
        build_settings: A `list` of `struct` values as returned by
            `pkginfos.new_build_setting`.

    Returns:
        A `struct` representing the linker settings.
    """
    linked_libraries = []
    linked_frameworks = []
    for bs in build_settings:
        if bs.kind == build_setting_kinds.linked_library:
            linked_libraries.append(bs)
        elif bs.kind == build_setting_kinds.linked_framework:
            linked_frameworks.append(bs)
        else:
            # We do not recognize the setting.
            pass
    if len(linked_libraries) == 0 and len(linked_frameworks) == 0:
        return None
    return struct(
        linked_libraries = linked_libraries,
        linked_frameworks = linked_frameworks,
    )

# MARK: - Binary Target

def _new_artifact_download_info(url, checksum):
    return struct(
        url = url,
        checksum = checksum,
    )

# MARK: - Resources

def _new_resource(path, rule):
    """Create a resource.

    Args:
        path: The relative path to the resource as a `string`.
        rule: A `struct` as returned by `pkginfos.new_resource_rule`.

    Returns:
        A `struct` representing a target resource.
    """
    return struct(
        path = path,
        rule = rule,
    )

def _new_resource_rule(process = None, copy = None, embed_in_code = None):
    """Create a resource rule.

    Args:
        process: Optional. A `struct` as returned by `pkginfos.new_resource_rule_process`.
        copy: Optional. A `bool` specifying whether it is a copy action.
        embed_in_code: Optional. A `bool` specifying whether it is an embedInCode.

    Returns:
        A `struct` representing a resource rule.
    """
    arg_cnt = 0
    if process != None:
        arg_cnt += 1
    if copy != None:
        arg_cnt += 1
    if embed_in_code != None:
        arg_cnt += 1
    if arg_cnt == 0:
        fail("Must specify one of the following: process, copy, or embed_in_code.")
    if arg_cnt > 1:
        fail("Only one can be specified: process, copy, or embed_in_code.")
    return struct(
        process = process,
        copy = copy,
        embed_in_code = embed_in_code,
    )

def _new_resource_rule_process(localization = None):
    """Create a resource rule process.

    Args:
        localization: Optional. The localization as a `string`.

    Returns:
        A `struct` representing a resource rule process.
    """
    return struct(
        localization = localization,
    )

def _new_resource_from_desc_map(desc_map, pkg_path):
    path = desc_map["path"]
    if path.startswith("./"):
        path = path[2:]
    elif paths.is_absolute(path):
        path = paths.relativize(path, pkg_path)
    return _new_resource(
        path = path,
        rule = _new_resource_rule_from_desc_json_map(desc_map["rule"]),
    )

def _new_resource_rule_from_desc_json_map(desc_map):
    process = _new_resource_rule_process_from_desc_json_map(
        desc_map.get("process"),
    )
    copy = True if desc_map.get("copy") != None else None
    embed_in_code = True if desc_map.get("embedInCode") != None else None
    return _new_resource_rule(
        process = process,
        copy = copy,
        embed_in_code = embed_in_code,
    )

def _new_resource_rule_process_from_desc_json_map(desc_map):
    if desc_map == None:
        return None
    return _new_resource_rule_process(
        localization = desc_map.get("localization"),
    )

def _new_resource_from_discovered_resource(path):
    # Building the resource to look like the structures defined in
    # https://github.com/apple/swift-package-manager/blob/main/Sources/PackageLoading/TargetSourcesBuilder.swift#L634-L677
    return _new_resource(
        path = path,
        rule = _new_resource_rule(
            process = _new_resource_rule_process(
                localization = _localization_from(path),
            ),
        ),
    )

def _localization_from(path):
    # Extract the implict localization from the path if its parent folder ends in ".lproj"
    # https://github.com/swiftlang/swift-package-manager/blob/2f03e7a16e2c4d08a3a16f16cca627ff53b70271/Sources/PackageLoading/TargetSourcesBuilder.swift#L312-L318
    parent_dir = paths.basename(paths.dirname(path))

    (localization, extension) = paths.split_extension(parent_dir)

    if extension == ".lproj":
        return localization

    return None

# MARK: - Constants

target_types = struct(
    binary = "binary",
    executable = "executable",
    library = "library",
    macro = "macro",
    plugin = "plugin",
    regular = "regular",
    system = "system",
    test = "test",
    all_values = [
        "binary",
        "executable",
        "library",
        "macro",
        "plugin",
        "regular",
        "system",
        "test",
    ],
)

module_types = struct(
    binary = "BinaryTarget",
    clang = "ClangTarget",
    plugin = "PluginTarget",
    swift = "SwiftTarget",
    system_library = "SystemLibraryTarget",
    all_values = [
        "BinaryTarget",
        "ClangTarget",
        "PluginTarget",
        "SwiftTarget",
        "SystemLibraryTarget",
    ],
)

library_type_kinds = struct(
    automatic = "automatic",
    dynamic = "dynamic",
    static = "static",
    all_values = ["automatic", "dynamic", "static"],
)

build_setting_kinds = struct(
    define = "define",
    header_search_path = "headerSearchPath",
    linked_framework = "linkedFramework",
    linked_library = "linkedLibrary",
    unsafe_flags = "unsafeFlags",
    language_modes = "swiftLanguageMode",
    experimental_features = "enableExperimentalFeature",
    upcoming_features = "enableUpcomingFeature",
)

# MARK: - API Definition

pkginfos = struct(
    enabled_traits_from_dump_manifest = _enabled_traits_from_dump_manifest,
    get = _get,
    new = _new,
    new_artifact_download_info = _new_artifact_download_info,
    new_build_setting = _new_build_setting,
    new_build_setting_condition = _new_build_setting_condition,
    new_build_settings_from_json = _new_build_settings_from_json,
    new_by_name_reference = _new_by_name_reference,
    new_clang_settings = _new_clang_settings,
    new_clang_src_info = _new_clang_src_info,
    new_dependency = _new_dependency,
    new_dependency_requirement = _new_dependency_requirement,
    new_file_system = _new_file_system,
    new_from_parsed_json = _new_from_parsed_json,
    new_library_type = _new_library_type,
    new_linker_settings = _new_linker_settings,
    new_objc_src_info = _new_objc_src_info,
    new_pin = _new_pin,
    new_pin_from_resolved_dep_map = _new_pin_from_resolved_dep_map,
    new_pin_state = _new_pin_state,
    new_platform = _new_platform,
    new_product = _new_product,
    new_product_reference = _new_product_reference,
    new_product_type = _new_product_type,
    new_registry = _new_registry,
    new_resource = _new_resource,
    new_resource_rule = _new_resource_rule,
    new_resource_rule_process = _new_resource_rule_process,
    new_source_control = _new_source_control,
    new_swift_settings = _new_swift_settings,
    new_swift_src_info = _new_swift_src_info,
    new_target = _new_target,
    new_target_dependency = _new_target_dependency,
    new_target_dependency_condition = _new_target_dependency_condition,
    new_target_dependency_from_dump_json_map = _new_target_dependency_from_dump_json_map,
    new_target_reference = _new_target_reference,
    new_version_range = _new_version_range,
)

pkginfos_testing = struct(
    describe_package_args = _describe_package_args,
    dump_package_args = _dump_package_args,
    hdr_paths_under = _hdr_paths_under,
    implicit_xcprivacy_resources = _implicit_xcprivacy_resources,
    new_clang_src_info_from_sources = _new_clang_src_info_from_sources,
    new_dependency_from_desc_json_map = _new_dependency_from_desc_json_map,
    new_swift_src_info_from_sources = _new_swift_src_info_from_sources,
)
