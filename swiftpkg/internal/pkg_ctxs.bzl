"""Module for creating a module index context for a package info."""

load(":bazel_repo_names.bzl", "bazel_repo_names")
load(":bazel_target_mods.bzl", btm = "bazel_target_mods")
load(":manual_target_deps.bzl", "manual_target_deps")
load(":minimum_os_versions.bzl", "minimum_os_versions")
load(":pkginfo_dependencies.bzl", "pkginfo_dependencies")
load(":pkginfos.bzl", "pkginfos", "target_types")
load(":repository_utils.bzl", "repository_utils")

def _read(
        repository_ctx,
        repo_dir,
        env,
        cached_json_directory,
        resolved_pkg_map = None,
        registries_directory = None,
        replace_scm_with_registry = False,
        target_deps = {},
        module_aliases = {},
        dep_module_aliases = "",
        bazel_target_mods = "",
        system_sdk_deps = False,
        binary_target_deps = False,
        header_symlinks = [],
        minimum_os_defaults = {}):
    pkg_info = pkginfos.get(
        repository_ctx = repository_ctx,
        directory = repo_dir,
        env = env,
        cached_json_directory = cached_json_directory,
        resolved_pkg_map = resolved_pkg_map,
        registries_directory = registries_directory,
        replace_scm_with_registry = replace_scm_with_registry,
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
    )
    package_repos = _read_package_repos(repository_ctx)
    repository_ctx.file(
        minimum_os_versions.file_name,
        content = minimum_os_versions.to_starlark(
            pkg_info,
            dep_repo_names = _dep_repo_names(
                pkg_info,
                package_repos.get("repo_names", []),
                canonical_name = repository_ctx.name,
                package_name = repository_utils.package_name(repository_ctx),
            ),
            defaults = minimum_os_versions.effective_defaults(
                minimum_os_defaults,
                package_repos.get("sdk_minimum_os", {}),
            ),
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
        system_sdk_deps = False,
        binary_target_deps = False,
        header_symlinks = []):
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

def _read_package_repos(repository_ctx):
    """Reads the `package_repos` file that `swift_deps` generated.

    Args:
        repository_ctx: A `repository_ctx`.

    Returns:
        The decoded `dict`; empty without the file.
    """
    package_repos_label = getattr(repository_ctx.attr, "package_repos", None)
    if package_repos_label == None:
        return {}
    return json.decode(repository_ctx.read(package_repos_label))

def _dep_repo_names(pkg_info, declared_repo_names, canonical_name, package_name):
    """Maps this package's dependencies to their repositories.

    Dependency repositories are declared by the same module extension as this
    repository, so they share its canonical name prefix. The canonical name
    also finds the declared repository if the root module replaced it with
    `override_repo`. Only declared repositories are included: loading from an
    undeclared one fails, and a dependency can legitimately be absent (e.g.
    pruned from `Package.resolved` by SwiftPM's target-based resolution).

    Args:
        pkg_info: A `struct` as returned by `pkginfos.new`.
        declared_repo_names: A `list` of the package repositories' names.
        canonical_name: This repository's canonical name.
        package_name: This repository's name as declared.

    Returns:
        A `dict` mapping dependency identities to canonical repository names.
    """
    if not declared_repo_names:
        return {}
    if not canonical_name.endswith(package_name):
        fail("""\
Expected the canonical repository name '{canonical}' to end with the package \
repository name '{name}'.\
""".format(canonical = canonical_name, name = package_name))
    canonical_prefix = canonical_name[:len(canonical_name) - len(package_name)]

    repo_names = {
        identity: bazel_repo_names.from_identity(identity)
        for identity in _referenced_dependency_identities(pkg_info)
    }
    return {
        identity: canonical_prefix + repo_name
        for identity, repo_name in repo_names.items()
        if repo_name in declared_repo_names
    }

pkg_ctxs = struct(
    dep_repo_names = _dep_repo_names,
    new = _new,
    read = _read,
    referenced_dependency_identities = _referenced_dependency_identities,
)
