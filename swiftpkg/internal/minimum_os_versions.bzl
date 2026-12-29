"""Package platform version helpers for minimum OS transition wrappers."""

load(
    "//config_settings/spm/platform:platforms.bzl",
    spm_platforms = "platforms",
)
load(":minimum_os_platforms.bzl", "minimum_os_platforms")
load(":pkginfo_dependencies.bzl", "pkginfo_dependencies")
load(":pkginfos.bzl", "target_types")

_MINIMUM_OS_CONFIG_BY_PLATFORM = minimum_os_platforms.by_platform()

# Written to the root of every generated package repository. See `_to_starlark`.
_FILE_NAME = "minimum_os_versions.bzl"

def _fallback(platform_name):
    platform_name = spm_platforms.normalize(platform_name)
    config = _MINIMUM_OS_CONFIG_BY_PLATFORM.get(platform_name)
    if config == None:
        fail("No fallback minimum OS is defined for platform '{}'.".format(platform_name))
    return config.fallback

def _version_tuple(value):
    components = str(value).split(".") + ["0", "0", "0"]
    return tuple([int(x if x.isdigit() else "0") for x in components[0:3]])

def _is_higher(version, other):
    return _version_tuple(version) > _version_tuple(other)

def _validate_defaults(defaults):
    """Returns an error `string` for invalid undeclared-platform defaults.

    Args:
        defaults: A `dict` mapping platform names to version `string` values
            used for platforms a package doesn't declare.

    Returns:
        An error `string`, or `None` when the defaults are valid.
    """
    for platform_name, version in defaults.items():
        config = _MINIMUM_OS_CONFIG_BY_PLATFORM.get(platform_name)
        if config == None:
            return (
                "Unknown platform '{}' in the minimum OS defaults; " +
                "expected one of: {}."
            ).format(
                platform_name,
                ", ".join(sorted(_MINIMUM_OS_CONFIG_BY_PLATFORM.keys())),
            )
        if _is_higher(config.fallback, version):
            return (
                "The {} minimum OS default {} is below SwiftPM's oldest " +
                "supported version, {}."
            ).format(
                platform_name,
                version,
                config.fallback,
            )
    return None

def _effective_defaults(overrides, sdk_minimum_os):
    """Picks the version for each platform a package doesn't declare.

    In order: the root's override (`swift_deps.configure_default_minimum_os`),
    then the selected Xcode SDK's minimum deployment target, then SwiftPM's
    fallback (off macOS or when the SDK can't be read). An SDK minimum below
    SwiftPM's fallback isn't used.

    Args:
        overrides: A `dict` mapping platform names to version `string` values.
        sdk_minimum_os: A `dict` mapping platform names to the SDKs' minimum
            deployment targets.

    Returns:
        A `dict` mapping platform names to version `string` values, for the
        platforms that have an override or an SDK minimum.
    """
    defaults = {}
    for platform_name, config in _MINIMUM_OS_CONFIG_BY_PLATFORM.items():
        if overrides.get(platform_name):
            defaults[platform_name] = overrides[platform_name]
        elif (sdk_minimum_os.get(platform_name) and
              not _is_higher(config.fallback, sdk_minimum_os[platform_name])):
            defaults[platform_name] = sdk_minimum_os[platform_name]
    return defaults

def _by_platform(pkg_info, dep_versions = [], defaults = {}):
    """Derives the effective minimum OS version for each supported platform.

    SwiftPM compiles a module against the highest deployment target found
    among the declaring package and the packages it depends on. Mirror that by
    starting from the declared version (never below the fallback, the oldest
    supported version) and raising each platform to the highest version
    required by any dependency. A version is never lowered.

    Args:
        pkg_info: A `struct` as returned by `pkginfos.new`.
        dep_versions: A `list` of `dict` values as returned by this function,
            one per package dependency, holding the effective versions of
            that dependency.
        defaults: A `dict` mapping platform names to the version used when
            the package doesn't declare that platform, in place of the
            fallback (see `swift_deps.configure_default_minimum_os`).

    Returns:
        A `dict` mapping supported platform names to version `string` values.
    """
    versions = {
        platform_name: defaults.get(platform_name) or config.fallback
        for platform_name, config in _MINIMUM_OS_CONFIG_BY_PLATFORM.items()
    }

    for platform in pkg_info.platforms:
        config = _MINIMUM_OS_CONFIG_BY_PLATFORM.get(platform.name)
        if config != None:
            # Like Xcode, never go below the oldest supported version. A
            # declared version replaces the default, even a higher one.
            if _is_higher(platform.version, config.fallback):
                versions[platform.name] = platform.version
            else:
                versions[platform.name] = config.fallback

    for dep in dep_versions:
        for platform_name, version in dep.items():
            if platform_name not in _MINIMUM_OS_CONFIG_BY_PLATFORM:
                continue
            if version and _is_higher(version, versions[platform_name]):
                versions[platform_name] = version

    return versions

def _dependency_versions(
        dep_versions_by_identity,
        pkg_info,
        dep_name,
        product_name,
        prefix = ""):
    """Looks up the effective versions exported by an external dependency.

    Args:
        dep_versions_by_identity: A `dict` mapping package identities to a
            `dict` with `package` and `products` keys (see
            `minimum_os_versions.new_exported`).
        pkg_info: A `struct` as returned by `pkginfos.new`.
        dep_name: The dependency (package) name referenced by a target dependency.
        product_name: The referenced product name.
        prefix: `"floor_"` for the dependency's declared floors, `""` for its
            effective versions.

    Returns:
        A `dict` of platform versions, or `None` when the dependency is not
        known or exports nothing.
    """
    dep = pkginfo_dependencies.get_by_name(pkg_info.dependencies, dep_name)
    if dep == None:
        return None
    exported = dep_versions_by_identity.get(dep.identity)
    if exported == None:
        return None
    products = exported.get(prefix + "products", exported.get("products", {}))
    versions = products.get(product_name)
    if versions == None:
        # Unknown product: fall back to the package-wide maximum, which is
        # never lower than any of its products.
        versions = exported.get(prefix + "package", exported.get("package"))
    return versions

def _condition_platforms(condition):
    """Returns the platforms a conditional dependency applies to.

    Mirrors `bzl_selects.new_from_target_dependency_condition`, which emits
    conditional dependencies as per-platform `select()` branches, so a
    dependency only raises the floors of platforms whose builds include it.

    Args:
        condition: A `struct` as returned by
            `pkginfos.new_target_dependency_condition`, or `None`.

    Returns:
        A `list` of platform names, or `None` when the dependency applies to
        every platform (no condition, or only traits or unsupported
        platforms).
    """
    if condition == None:
        return None
    names = [
        "macos" if name == "driverkit" else name
        for name in spm_platforms.supported(condition.platforms)
    ]
    return names or None

def _restrict(versions, platforms):
    if platforms == None:
        return versions
    return {
        name: version
        for name, version in versions.items()
        if name in platforms
    }

def _for_targets(pkg_info, dep_versions_by_identity = {}, defaults = {}):
    """Derives effective minimum OS versions and floors for non-test targets.

    The effective versions use `defaults` for undeclared platforms; the
    floors are what the package's and its dependencies' declarations alone
    require (SwiftPM's fallbacks for undeclared platforms). Where a floor is
    below the effective version, the effective version comes from a default,
    which the wrapper's import check says, with how to change it (see
    `minimum_os_transition`).

    Args:
        pkg_info: A `struct` as returned by `pkginfos.new`.
        dep_versions_by_identity: A `dict` mapping dependency package
            identities to the `dict` those packages exported (see
            `minimum_os_versions.new_exported`).
        defaults: A `dict` of versions for platforms the package doesn't
            declare, as for `minimum_os_versions.by_platform`.

    Returns:
        A `struct` as returned by the effective derivation, with a `floor`
        field holding the same `struct` for the declared floors.
    """
    effective = _derive_for_targets(
        pkg_info,
        dep_versions_by_identity,
        defaults,
        "",
    )
    floor = _derive_for_targets(
        pkg_info,
        dep_versions_by_identity,
        {},
        "floor_",
    )
    return struct(
        targets = effective.targets,
        products = effective.products,
        package = effective.package,
        floor = floor,
    )

def _derive_for_targets(pkg_info, dep_versions_by_identity, defaults, prefix):
    """Derives minimum OS versions for each non-test target.

    Mirrors SwiftPM, which raises a module's deployment target to the
    highest floor among its package, the packages providing the products it
    depends on, and the in-package targets it depends on (transitively).

    Args:
        pkg_info: A `struct` as returned by `pkginfos.new`.
        dep_versions_by_identity: A `dict` mapping dependency package
            identities to the `dict` those packages exported (see
            `minimum_os_versions.new_exported`).
        defaults: A `dict` of versions for platforms the package doesn't
            declare, as for `minimum_os_versions.by_platform`.
        prefix: Which of the dependencies' exported versions to read (see
            `_dependency_versions`).

    Returns:
        A `struct` with `targets` (target name to versions), `products`
        (product name to versions) and `package` (the package-wide maximum).
    """
    declared = _by_platform(pkg_info, defaults = defaults)
    targets = [t for t in pkg_info.targets if t.type != target_types.test]
    products_by_name = {p.name: p for p in pkg_info.products}
    target_names = [t.name for t in targets]
    versions_by_target = {name: declared for name in target_names}

    def _product_targets_versions(product):
        return [
            versions_by_target[tname]
            for tname in product.targets
            if tname in versions_by_target
        ]

    def _unconditional_dep_versions_list(target_dep):
        if target_dep.target:
            tname = target_dep.target.target_name
            return [versions_by_target[tname]] if tname in versions_by_target else []
        if target_dep.product:
            ref = target_dep.product
            if ref.dep_name == pkg_info.name:
                product = products_by_name.get(ref.product_name)
                return _product_targets_versions(product) if product else []
            versions = _dependency_versions(
                dep_versions_by_identity,
                pkg_info,
                ref.dep_name,
                ref.product_name,
                prefix,
            )
            return [versions] if versions else []
        if target_dep.by_name:
            name = target_dep.by_name.name
            if name in versions_by_target:
                return [versions_by_target[name]]
            if name in products_by_name:
                return _product_targets_versions(products_by_name[name])
            versions = _dependency_versions(
                dep_versions_by_identity,
                pkg_info,
                name,
                name,
                prefix,
            )
            return [versions] if versions else []
        return []

    def _dep_versions_list(target_dep):
        ref = target_dep.target or target_dep.product or target_dep.by_name
        platforms = _condition_platforms(ref.condition if ref else None)
        return [
            _restrict(versions, platforms)
            for versions in _unconditional_dep_versions_list(target_dep)
        ]

    # In-package target dependencies form a DAG, so at most one pass per
    # target is needed to reach a fixed point.
    for _ in range(len(targets) + 1):
        changed = False
        for target in targets:
            dep_versions = []
            for target_dep in target.dependencies:
                dep_versions.extend(_dep_versions_list(target_dep))
            versions = _by_platform(pkg_info, dep_versions, defaults = defaults)
            if versions != versions_by_target[target.name]:
                versions_by_target[target.name] = versions
                changed = True
        if not changed:
            break

    return struct(
        targets = versions_by_target,
        products = {
            name: _by_platform(
                pkg_info,
                _product_targets_versions(product),
                defaults = defaults,
            )
            for name, product in products_by_name.items()
        },
        package = _by_platform(
            pkg_info,
            versions_by_target.values(),
            defaults = defaults,
        ),
    )

def _new_exported(effective):
    """Creates the `dict` a package exports for its dependents.

    Args:
        effective: A `struct` as returned by `minimum_os_versions.for_targets`.

    Returns:
        A `dict` with `package` and `products` keys, and `floor_package` and
        `floor_products` for the declared floors.
    """
    return {
        "floor_package": effective.floor.package,
        "floor_products": effective.floor.products,
        "package": effective.package,
        "products": effective.products,
    }

def _transition_attrs(versions, floors = {}):
    """Maps effective platform versions to `spm_minimum_os_*` wrapper attributes.

    Args:
        versions: A `dict` as returned by `minimum_os_versions.by_platform`.
        floors: A `dict` of declared floors (see `for_targets`). The platforms
            whose effective version is above its floor, so comes from a
            default, are listed in `defaulted_minimum_os`, only when there
            are any.

    Returns:
        A `dict` of wrapper attribute names to values.
    """
    attrs = {}
    defaulted = []
    for platform_name, config in _MINIMUM_OS_CONFIG_BY_PLATFORM.items():
        attrs[config.attr_name] = versions[platform_name]
        floor = floors.get(platform_name)
        if floor and _is_higher(versions[platform_name], floor):
            defaulted.append(platform_name)
    if defaulted:
        attrs["defaulted_minimum_os"] = sorted(defaulted)
    return attrs

def _target_attrs(effective, target_name):
    """Returns the wrapper attributes for a target.

    Args:
        effective: A `struct` as returned by `minimum_os_versions.for_targets`.
        target_name: The target's name. Targets that aren't derived
            individually (tests) get the package-wide versions.

    Returns:
        A `dict` as returned by `minimum_os_versions.transition_attrs`.
    """
    return _transition_attrs(
        effective.targets.get(target_name, effective.package),
        effective.floor.targets.get(target_name, effective.floor.package),
    )

def _to_starlark(pkg_info, dep_repo_names = {}, defaults = {}):
    """Generates a package repository's `minimum_os_versions.bzl`.

    The versions depend on those of the package's dependencies. They are
    derived when Bazel loads this file, not while it fetches the repository:
    a repository rule can only wait for one other repository at a time, while
    Bazel fetches the repositories a file loads from in parallel.

    Args:
        pkg_info: A `struct` as returned by `pkginfos.new`.
        dep_repo_names: A `dict` mapping the identities of the dependencies
            to load versions from to their canonical repository names.
        defaults: A `dict` of versions for platforms the package doesn't
            declare, as for `minimum_os_versions.by_platform`.

    Returns:
        The file's content as a `string`.
    """
    identities = sorted(dep_repo_names.keys())
    lines = [
        """load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_wrappers.bzl", "minimum_os_wrappers")""",
    ] + [
        """load("@@{}//:{}", dep_{} = "MINIMUM_OS_VERSIONS")""".format(
            dep_repo_names[identity],
            _FILE_NAME,
            idx,
        )
        for idx, identity in enumerate(identities)
    ] + [
        "",
        "_WRAPPERS = minimum_os_wrappers.new(",
        "    pkg_info = struct(",
        "        name = {},".format(repr(pkg_info.name)),
        "        dependencies = {},".format(repr([
            struct(identity = d.identity, name = d.name)
            for d in pkg_info.dependencies
        ])),
        "        platforms = {},".format(repr(pkg_info.platforms)),
        "        products = {},".format(repr([
            struct(name = p.name, targets = p.targets)
            for p in pkg_info.products
        ])),
        "        targets = {},".format(repr([
            struct(name = t.name, type = t.type, dependencies = t.dependencies)
            for t in pkg_info.targets
            if t.type != target_types.test
        ])),
        "    ),",
        "    dep_versions = {",
    ] + [
        "        {}: dep_{},".format(repr(identity), idx)
        for idx, identity in enumerate(identities)
    ] + [
        "    },",
        "    defaults = {},".format(repr(defaults)),
        ")",
        "",
        "MINIMUM_OS_VERSIONS = _WRAPPERS.exported",
        "spm_minimum_os_binary = _WRAPPERS.binary",
        "spm_minimum_os_target = _WRAPPERS.target",
        "spm_minimum_os_test = _WRAPPERS.test",
        "",
    ]
    return "\n".join(lines)

minimum_os_versions = struct(
    by_platform = _by_platform,
    effective_defaults = _effective_defaults,
    fallback = _fallback,
    file_name = _FILE_NAME,
    for_targets = _for_targets,
    is_higher = _is_higher,
    new_exported = _new_exported,
    target_attrs = _target_attrs,
    to_starlark = _to_starlark,
    transition_attrs = _transition_attrs,
    validate_defaults = _validate_defaults,
)
