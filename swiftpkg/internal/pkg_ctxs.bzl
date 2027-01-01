"""Module for creating a module index context for a package info."""

load(":bazel_repo_names.bzl", "bazel_repo_names")
load(":bazel_target_mods.bzl", btm = "bazel_target_mods")
load(":manual_target_deps.bzl", "manual_target_deps")
load(":minimum_os_versions.bzl", "minimum_os_versions")
load(":pkginfo_dependencies.bzl", "pkginfo_dependencies")
load(":pkginfos.bzl", "pkginfos", "target_types")
load(":repository_utils.bzl", "repository_utils")

# Written to the root of every generated package repository. Holds the
# package's effective minimum OS versions per platform (declared floors raised
# to satisfy dependencies) for each product and for the package as a whole, so
# that dependent package repositories can raise their own floors in turn.
_MINIMUM_OS_VERSIONS_FILE = "minimum_os_versions.json"

def _read(
        repository_ctx,
        repo_dir,
        dump_manifest,
        desc_manifest,
        resolved_pkg_map = None,
        target_deps = {},
        module_aliases = {},
        dep_module_aliases = "",
        bazel_target_mods = "",
        system_sdk_deps = False,
        binary_target_deps = False,
        source_directory = None,
        header_symlinks = [],
        minimum_os_defaults = {}):
    """Reads the package from the slice's cached manifests.

    Args:
        repository_ctx: A `repository_ctx`.
        repo_dir: The repository directory as a `string`.
        dump_manifest: The decoded cached `dump.json` as a `dict`.
        desc_manifest: The decoded cached `desc.json` as a `dict`.
        resolved_pkg_map: Optional. The decoded `Package.resolved`.
        target_deps: The `configure_package` `target_deps`.
        module_aliases: The package's SE-0339 module aliases.
        dep_module_aliases: The JSON of all aliases by identity, or `""`.
        bazel_target_mods: The encoded target modifications.
        system_sdk_deps: The effective SDK dependency inference setting.
        binary_target_deps: The effective binary-target inference setting.
        source_directory: Optional. The package's original directory;
            relative local dependency paths are resolved against it.
        header_symlinks: The header symlinks removed from the repository,
            as `struct` values from `header_symlinks.new_link`.
        minimum_os_defaults: A `dict` of platform name to minimum OS version
            for platforms the package does not declare.

    Returns:
        A `struct` as returned by `pkg_ctxs.new`.
    """
    pkg_info = pkginfos.new_from_manifests(
        repository_ctx,
        directory = repo_dir,
        dump_manifest = dump_manifest,
        desc_manifest = desc_manifest,
        resolved_pkg_map = resolved_pkg_map,
        source_directory = source_directory,
    )
    pkg_ctx = _new(
        pkg_info = pkg_info,
        repo_name = repository_utils.package_name(repository_ctx),
        target_deps = target_deps,
        module_aliases = module_aliases,
        dep_module_aliases = dep_module_aliases,
        bazel_target_mods = bazel_target_mods,
        system_sdk_deps = system_sdk_deps,
        binary_target_deps = binary_target_deps,
        header_symlinks = header_symlinks,
        minimum_os_defaults = minimum_os_versions.effective_defaults(
            minimum_os_defaults,
            _read_sdk_minimum_os(repository_ctx),
        ),
        dep_minimum_os_versions = _read_dep_minimum_os_versions(
            repository_ctx,
            pkg_info,
        ),
    )
    repository_ctx.file(
        _MINIMUM_OS_VERSIONS_FILE,
        content = json.encode_indent(
            minimum_os_versions.new_exported(pkg_ctx.minimum_os_versions),
            indent = "  ",
        ),
        executable = False,
    )
    return pkg_ctx

def _new(
        pkg_info,
        repo_name,
        target_deps = {},
        module_aliases = {},
        dep_module_aliases = "",
        bazel_target_mods = "",
        dep_minimum_os_versions = {},
        system_sdk_deps = False,
        binary_target_deps = False,
        header_symlinks = [],
        minimum_os_defaults = {}):
    manual_target_deps.validate(pkg_info, target_deps)

    # A package's sources may import an aliased module under its original
    # name when the package renames the module itself or when a direct
    # dependency renames it (a package can only import modules from packages
    # that it declares directly). Collect the `-module-alias` mappings that
    # apply to this package's Swift targets. The package that renames a
    # module needs the alias as well: package sources commonly self-qualify
    # with their own module name.
    aliases_by_identity = json.decode(dep_module_aliases) if dep_module_aliases else {}
    module_alias_flags = dict(module_aliases)
    for dep in pkg_info.dependencies:
        module_alias_flags.update(aliases_by_identity.get(dep.identity, {}))

    decoded_bazel_target_mods = btm.decode(bazel_target_mods)
    btm.validate(decoded_bazel_target_mods)

    return struct(
        pkg_info = pkg_info,
        repo_name = repo_name,
        target_deps = target_deps,
        module_aliases = module_aliases,
        module_alias_flags = module_alias_flags,
        bazel_target_mods = decoded_bazel_target_mods,
        system_sdk_deps = system_sdk_deps,
        binary_target_deps = binary_target_deps,
        # Header symlinks removed from the repository, as `struct` values from
        # `header_symlinks.new_link`. The BUILD file recreates them.
        header_symlinks = header_symlinks,
        # Effective minimum OS versions per target, product and package. See
        # `minimum_os_versions.for_targets`.
        minimum_os_versions = minimum_os_versions.for_targets(
            pkg_info,
            dep_minimum_os_versions,
            defaults = minimum_os_defaults,
        ),
    )

def _referenced_dependency_identities(pkg_info):
    """Identities of the external packages used by this package's built targets.

    Test targets are skipped because they are not generated (their external
    dependencies may not even be resolved). Mirrors the resolution performed
    by `pkginfo_target_deps` for product and by-name references.

    Args:
        pkg_info: A `struct` as returned by `pkginfos.new`.

    Returns:
        A sorted `list` of package identity `string` values.
    """
    local_names = [t.name for t in pkg_info.targets] + [p.name for p in pkg_info.products]
    identities = {}
    for target in pkg_info.targets:
        if target.type == target_types.test:
            continue
        for target_dep in target.dependencies:
            dep_name = None
            if target_dep.product:
                if target_dep.product.dep_name == pkg_info.name:
                    continue
                dep_name = target_dep.product.dep_name
            elif target_dep.by_name:
                if target_dep.by_name.name in local_names:
                    continue
                dep_name = target_dep.by_name.name
            if dep_name == None:
                continue
            dep = pkginfo_dependencies.get_by_name(pkg_info.dependencies, dep_name)
            if dep != None:
                identities[dep.identity] = None
    return sorted(identities.keys())

def _read_sdk_minimum_os(repository_ctx):
    """Reads the SDK minimum deployment targets that `swift_deps` found.

    Args:
        repository_ctx: A `repository_ctx`.

    In v2 the extension does not record them yet, so this returns an empty
    `dict` and undeclared platforms use the root override or SwiftPM's
    fallback. See #2880.

    Returns:
        A `dict` mapping platform names to version `string` values; empty
        when the `package_repos` file has none.
    """
    package_repos_label = getattr(repository_ctx.attr, "package_repos", None)
    if package_repos_label == None:
        return {}
    return json.decode(
        repository_ctx.read(package_repos_label),
    ).get("sdk_minimum_os", {})

def _read_dep_minimum_os_versions(repository_ctx, pkg_info):
    """Reads the effective minimum OS versions of this package's dependencies.

    Dependency repositories are declared by the same module extension as this
    repository, so they share its canonical name prefix. Only repositories
    listed in the `package_repos` file are read: referencing an undeclared
    repository fails the fetch, and a dependency can legitimately be absent
    (e.g. pruned from `Package.resolved` by SwiftPM's target-based
    resolution). Repositories without the versions file (unresolved
    placeholders) contribute nothing.

    Args:
        repository_ctx: A `repository_ctx`.
        pkg_info: A `struct` as returned by `pkginfos.new`.

    Returns:
        A `dict` mapping dependency identities to the `dict` each dependency
        exported (see `minimum_os_versions.new_exported`).
    """
    package_repos_label = getattr(repository_ctx.attr, "package_repos", None)
    if package_repos_label == None:
        return {}
    declared_repo_names = json.decode(
        repository_ctx.read(package_repos_label),
    ).get("repo_names", [])

    package_name = repository_utils.package_name(repository_ctx)
    canonical_name = repository_ctx.name
    if not canonical_name.endswith(package_name):
        fail("""\
Expected the canonical repository name '{canonical}' to end with the package \
repository name '{name}'.\
""".format(canonical = canonical_name, name = package_name))
    canonical_prefix = canonical_name[:len(canonical_name) - len(package_name)]

    dep_versions = {}
    for identity in _referenced_dependency_identities(pkg_info):
        dep_repo_name = bazel_repo_names.from_identity(identity)
        if dep_repo_name not in declared_repo_names:
            continue
        label = Label("@@{prefix}{repo}//:{file}".format(
            prefix = canonical_prefix,
            repo = dep_repo_name,
            file = _MINIMUM_OS_VERSIONS_FILE,
        ))
        if not repository_ctx.path(label).exists:
            continue
        dep_versions[identity] = json.decode(repository_ctx.read(label))
    return dep_versions

pkg_ctxs = struct(
    new = _new,
    read = _read,
    referenced_dependency_identities = _referenced_dependency_identities,
)
