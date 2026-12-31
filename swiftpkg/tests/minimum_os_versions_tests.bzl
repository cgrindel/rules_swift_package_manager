"""Tests for package minimum OS version helpers."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//swiftpkg/internal:minimum_os_versions.bzl", "minimum_os_versions")
load("//swiftpkg/internal:pkginfos.bzl", "pkginfos")

def _pkg_info(platforms = []):
    return struct(platforms = platforms)

def _ios(version):
    return pkginfos.new_platform("iOS", version)

def _macos(version):
    return pkginfos.new_platform("macOS", version)

def _transition_attrs_uses_declared_versions_test(ctx):
    env = unittest.begin(ctx)

    attrs = minimum_os_versions.transition_attrs(
        minimum_os_versions.by_platform(_pkg_info(platforms = [
            _ios("13.0"),
            _macos("10.15"),
            pkginfos.new_platform("tvOS", "13.0"),
            pkginfos.new_platform("visionOS", "1.0"),
            pkginfos.new_platform("watchOS", "6.0"),
        ])),
    )

    asserts.equals(env, {
        "ios_minimum_os": "13.0",
        "macos_minimum_os": "10.15",
        "tvos_minimum_os": "13.0",
        "visionos_minimum_os": "1.0",
        "watchos_minimum_os": "6.0",
    }, attrs)

    return unittest.end(env)

transition_attrs_uses_declared_versions_test = unittest.make(_transition_attrs_uses_declared_versions_test)

def _transition_attrs_uses_fallbacks_for_omitted_platforms_test(ctx):
    env = unittest.begin(ctx)

    attrs = minimum_os_versions.transition_attrs(
        minimum_os_versions.by_platform(_pkg_info(platforms = [
            _ios("13.0"),
            pkginfos.new_platform("linux", "5.0"),
        ])),
    )

    asserts.equals(env, {
        "ios_minimum_os": "13.0",
        "macos_minimum_os": "10.13",
        "tvos_minimum_os": "12.0",
        "visionos_minimum_os": "1.0",
        "watchos_minimum_os": "4.0",
    }, attrs)

    return unittest.end(env)

transition_attrs_uses_fallbacks_for_omitted_platforms_test = unittest.make(_transition_attrs_uses_fallbacks_for_omitted_platforms_test)

def _fallback_accepts_package_description_spelling_test(ctx):
    env = unittest.begin(ctx)

    asserts.equals(env, "1.0", minimum_os_versions.fallback("visionOS"))

    return unittest.end(env)

fallback_accepts_package_description_spelling_test = unittest.make(_fallback_accepts_package_description_spelling_test)

def _by_platform_raises_to_dependency_versions_test(ctx):
    env = unittest.begin(ctx)

    # swift-parsing declares iOS 13 / macOS 10.15 and depends on
    # swift-case-paths, which declares iOS 15 / macOS 12.
    case_paths = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("15.0"), _macos("12.0")]),
    )
    parsing = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0"), _macos("10.15")]),
        dep_versions = [case_paths],
    )

    asserts.equals(env, "15.0", parsing["ios"])
    asserts.equals(env, "12.0", parsing["macos"])
    asserts.equals(env, "12.0", parsing["tvos"])
    asserts.equals(env, "1.0", parsing["visionos"])
    asserts.equals(env, "4.0", parsing["watchos"])

    return unittest.end(env)

by_platform_raises_to_dependency_versions_test = unittest.make(_by_platform_raises_to_dependency_versions_test)

def _by_platform_never_lowers_declared_versions_test(ctx):
    env = unittest.begin(ctx)

    dep = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("12.0"), _macos("10.13")]),
    )
    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("16.0"), _macos("13.0")]),
        dep_versions = [dep],
    )

    asserts.equals(env, "16.0", actual["ios"])
    asserts.equals(env, "13.0", actual["macos"])

    return unittest.end(env)

by_platform_never_lowers_declared_versions_test = unittest.make(_by_platform_never_lowers_declared_versions_test)

def _by_platform_propagates_through_chain_test(ctx):
    env = unittest.begin(ctx)

    # leaf (iOS 17) <- middle (iOS 13) <- root (iOS 12 fallback). The root
    # does not depend on the leaf directly; it inherits the leaf's floor via
    # the middle package's effective versions.
    leaf = minimum_os_versions.by_platform(_pkg_info(platforms = [_ios("17.0")]))
    middle = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0")]),
        dep_versions = [leaf],
    )
    root = minimum_os_versions.by_platform(
        _pkg_info(),
        dep_versions = [middle],
    )

    asserts.equals(env, "17.0", middle["ios"])
    asserts.equals(env, "17.0", root["ios"])

    return unittest.end(env)

by_platform_propagates_through_chain_test = unittest.make(_by_platform_propagates_through_chain_test)

def _by_platform_takes_maximum_across_diamond_test(ctx):
    env = unittest.begin(ctx)

    # root -> left -> shared, root -> right -> shared. Each branch raises a
    # different platform; the root ends up with the maximum of each.
    shared = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("14.0"), _macos("11.0")]),
    )
    left = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("15.0")]),
        dep_versions = [shared],
    )
    right = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_macos("12.0")]),
        dep_versions = [shared],
    )
    root = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0"), _macos("10.15")]),
        dep_versions = [left, right],
    )

    asserts.equals(env, "15.0", root["ios"])
    asserts.equals(env, "12.0", root["macos"])

    return unittest.end(env)

by_platform_takes_maximum_across_diamond_test = unittest.make(_by_platform_takes_maximum_across_diamond_test)

def _by_platform_uses_dependency_fallback_when_platform_absent_test(ctx):
    env = unittest.begin(ctx)

    # The dependency does not declare iOS, so its effective iOS floor is the
    # SwiftPM fallback (12.0), which must not raise the importer's 13.0.
    dep = minimum_os_versions.by_platform(_pkg_info(platforms = [_macos("14.0")]))
    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0")]),
        dep_versions = [dep],
    )

    asserts.equals(env, "12.0", dep["ios"])
    asserts.equals(env, "13.0", actual["ios"])
    asserts.equals(env, "14.0", actual["macos"])

    return unittest.end(env)

by_platform_uses_dependency_fallback_when_platform_absent_test = unittest.make(_by_platform_uses_dependency_fallback_when_platform_absent_test)

def _by_platform_adopts_platform_declared_only_by_dependency_test(ctx):
    env = unittest.begin(ctx)

    # The importer only declares iOS; its tvOS floor is the fallback (12.0)
    # and is raised to the dependency's declared tvOS 16.
    dep = minimum_os_versions.by_platform(
        _pkg_info(platforms = [pkginfos.new_platform("tvOS", "16.0")]),
    )
    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0")]),
        dep_versions = [dep],
    )

    asserts.equals(env, "13.0", actual["ios"])
    asserts.equals(env, "16.0", actual["tvos"])

    return unittest.end(env)

by_platform_adopts_platform_declared_only_by_dependency_test = unittest.make(_by_platform_adopts_platform_declared_only_by_dependency_test)

def _by_platform_ignores_unsupported_dependency_platforms_test(ctx):
    env = unittest.begin(ctx)

    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0")]),
        dep_versions = [{"ios": "13.1", "linux": "99.0", "macos": ""}],
    )

    asserts.equals(env, {
        "ios": "13.1",
        "macos": "10.13",
        "tvos": "12.0",
        "visionos": "1.0",
        "watchos": "4.0",
    }, actual)

    return unittest.end(env)

by_platform_ignores_unsupported_dependency_platforms_test = unittest.make(_by_platform_ignores_unsupported_dependency_platforms_test)

def _by_platform_clamps_declared_below_fallback_to_fallback_test(ctx):
    env = unittest.begin(ctx)

    # iOS fallback = 12.0.  A package declaring iOS 11 must yield 12.0,
    # not 11.0: SwiftPM clamps to oldestSupportedVersion (12.0 for iOS).
    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("11.0")]),
    )

    asserts.equals(env, "12.0", actual["ios"])

    return unittest.end(env)

by_platform_clamps_declared_below_fallback_to_fallback_test = unittest.make(_by_platform_clamps_declared_below_fallback_to_fallback_test)

def _by_platform_keeps_declared_above_fallback_test(ctx):
    env = unittest.begin(ctx)

    # iOS fallback = 12.0.  A package declaring iOS 13 must yield 13.0.
    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0")]),
    )

    asserts.equals(env, "13.0", actual["ios"])

    return unittest.end(env)

by_platform_keeps_declared_above_fallback_test = unittest.make(_by_platform_keeps_declared_above_fallback_test)

def _is_higher_compares_numerically_test(ctx):
    env = unittest.begin(ctx)

    asserts.true(env, minimum_os_versions.is_higher("10.15", "10.13"))
    asserts.true(env, minimum_os_versions.is_higher("15.0", "9.0"))
    asserts.true(env, minimum_os_versions.is_higher("13.0.2", "13.0.1"))
    asserts.false(env, minimum_os_versions.is_higher("13.0", "13"))
    asserts.false(env, minimum_os_versions.is_higher("12.0", "13.0"))

    return unittest.end(env)

is_higher_compares_numerically_test = unittest.make(_is_higher_compares_numerically_test)

def _target(name, dependencies = [], type = "regular"):
    return struct(name = name, type = type, dependencies = dependencies)

def _product_dep(product_name, dep_name):
    return pkginfos.new_target_dependency(
        product = pkginfos.new_product_reference(product_name, dep_name),
    )

def _by_name_dep(name):
    return pkginfos.new_target_dependency(
        by_name = pkginfos.new_by_name_reference(name),
    )

def _target_dep(name):
    return pkginfos.new_target_dependency(
        target = pkginfos.new_target_reference(name),
    )

_CASE_PATHS = pkginfos.new_dependency(identity = "swift-case-paths", name = "swift-case-paths")

def _exported(ios, macos, products):
    versions = {"ios": ios, "macos": macos}
    return {
        "package": versions,
        "products": {name: versions for name in products},
    }

def _for_targets_raises_only_importing_targets_test(ctx):
    env = unittest.begin(ctx)

    # `Client` never imports the higher-floor dependency; only `Backend` and
    # the targets depending on it (via target, by-name and product references)
    # are raised. Test targets are ignored.
    pkg_info = struct(
        name = "xcmetrics",
        dependencies = [_CASE_PATHS],
        platforms = [_ios("13.0"), _macos("10.15")],
        products = [
            struct(name = "Client", targets = ["Client"]),
            struct(name = "Backend", targets = ["Backend"]),
            struct(name = "Server", targets = ["Server", "Client"]),
        ],
        targets = [
            _target("Client"),
            _target("Backend", [_product_dep("CasePaths", "swift-case-paths")]),
            _target("Server", [_target_dep("Backend")]),
            _target("Plugin", [_by_name_dep("Server")]),
            _target("App", [_product_dep("Backend", "xcmetrics")]),
            _target("BackendTests", [_by_name_dep("Backend")], type = "test"),
        ],
    )

    effective = minimum_os_versions.for_targets(
        pkg_info,
        {"swift-case-paths": _exported("15.0", "12.0", ["CasePaths"])},
    )

    asserts.equals(env, "13.0", effective.targets["Client"]["ios"])
    asserts.equals(env, "10.15", effective.targets["Client"]["macos"])
    for name in ["Backend", "Server", "Plugin", "App"]:
        asserts.equals(env, "15.0", effective.targets[name]["ios"], name)
        asserts.equals(env, "12.0", effective.targets[name]["macos"], name)
    asserts.false(env, "BackendTests" in effective.targets)

    asserts.equals(env, "13.0", effective.products["Client"]["ios"])
    asserts.equals(env, "15.0", effective.products["Backend"]["ios"])
    asserts.equals(env, "15.0", effective.products["Server"]["ios"])
    asserts.equals(env, "15.0", effective.package["ios"])
    asserts.equals(env, "12.0", effective.package["macos"])

    return unittest.end(env)

for_targets_raises_only_importing_targets_test = unittest.make(_for_targets_raises_only_importing_targets_test)

def _for_targets_uses_package_maximum_for_unknown_product_test(ctx):
    env = unittest.begin(ctx)

    pkg_info = struct(
        name = "swift-parsing",
        dependencies = [_CASE_PATHS],
        platforms = [_ios("13.0")],
        products = [],
        targets = [
            _target("Parsing", [_product_dep("Unlisted", "swift-case-paths")]),
            _target("ByName", [_by_name_dep("swift-case-paths")]),
            _target("Unknown", [_product_dep("Foo", "not-a-dependency")]),
        ],
    )

    effective = minimum_os_versions.for_targets(
        pkg_info,
        {"swift-case-paths": _exported("15.0", "12.0", ["CasePaths"])},
    )

    asserts.equals(env, "15.0", effective.targets["Parsing"]["ios"])
    asserts.equals(env, "15.0", effective.targets["ByName"]["ios"])
    asserts.equals(env, "13.0", effective.targets["Unknown"]["ios"])

    # Without exported versions for the dependency, declared floors apply.
    declared_only = minimum_os_versions.for_targets(pkg_info)
    asserts.equals(env, "13.0", declared_only.targets["Parsing"]["ios"])
    asserts.equals(env, "13.0", declared_only.package["ios"])

    return unittest.end(env)

for_targets_uses_package_maximum_for_unknown_product_test = unittest.make(_for_targets_uses_package_maximum_for_unknown_product_test)

def _conditional_product_dep(product_name, dep_name, platforms = [], traits = []):
    return pkginfos.new_target_dependency(
        product = pkginfos.new_product_reference(
            product_name,
            dep_name,
            condition = pkginfos.new_target_dependency_condition(
                platforms = platforms,
                traits = traits,
            ),
        ),
    )

def _for_targets_respects_dependency_platform_conditions_test(ctx):
    env = unittest.begin(ctx)

    # The dependency declares macOS 13 / iOS 16. `MacOnly` uses it only on
    # macOS, so only its macOS floor is raised: the dependency never enters an
    # iOS build (conditional deps become per-platform `select()` branches).
    # `DriverKit` maps to macOS like `bzl_selects` does. `Traits` has a
    # trait-only condition, which applies to every platform. `CatalystOnly`
    # lists only an unsupported platform and is treated as unconditional, as
    # `bzl_selects` includes it unconditionally.
    pkg_info = struct(
        name = "swift-game",
        dependencies = [_CASE_PATHS],
        platforms = [_ios("12.0"), _macos("10.15")],
        products = [struct(name = "MacOnly", targets = ["MacOnly"])],
        targets = [
            _target("MacOnly", [_conditional_product_dep("CasePaths", "swift-case-paths", platforms = ["macos"])]),
            _target("DriverKit", [_conditional_product_dep("CasePaths", "swift-case-paths", platforms = ["driverkit"])]),
            _target("Traits", [_conditional_product_dep("CasePaths", "swift-case-paths", traits = ["Feature"])]),
            _target("CatalystOnly", [_conditional_product_dep("CasePaths", "swift-case-paths", platforms = ["maccatalyst"])]),
            _target("DependsOnMacOnly", [_by_name_dep("MacOnly")]),
            _target(
                "MacOnlyInPackage",
                [pkginfos.new_target_dependency(
                    target = pkginfos.new_target_reference(
                        "Traits",
                        condition = pkginfos.new_target_dependency_condition(platforms = ["macOS"]),
                    ),
                )],
            ),
        ],
    )

    effective = minimum_os_versions.for_targets(
        pkg_info,
        {"swift-case-paths": _exported("16.0", "13.0", ["CasePaths"])},
    )

    for name in ["MacOnly", "DriverKit", "DependsOnMacOnly", "MacOnlyInPackage"]:
        asserts.equals(env, "13.0", effective.targets[name]["macos"], name)
        asserts.equals(env, "12.0", effective.targets[name]["ios"], name)
    for name in ["Traits", "CatalystOnly"]:
        asserts.equals(env, "13.0", effective.targets[name]["macos"], name)
        asserts.equals(env, "16.0", effective.targets[name]["ios"], name)
    asserts.equals(env, "12.0", effective.products["MacOnly"]["ios"])

    return unittest.end(env)

for_targets_respects_dependency_platform_conditions_test = unittest.make(_for_targets_respects_dependency_platform_conditions_test)

_SHARED = pkginfos.new_dependency(
    identity = "swift-shared",
    name = "swift-shared",
)

def _by_platform_uses_default_for_undeclared_platforms_test(ctx):
    env = unittest.begin(ctx)

    # Only iOS is declared: macOS uses the configured default, platforms
    # without one keep SwiftPM's fallback, and the declared iOS is unchanged
    # even though its default is higher.
    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0")]),
        defaults = {"ios": "17.0", "macos": "15.0"},
    )

    asserts.equals(env, "13.0", actual["ios"])
    asserts.equals(env, "15.0", actual["macos"])
    asserts.equals(env, "12.0", actual["tvos"])

    return unittest.end(env)

by_platform_uses_default_for_undeclared_platforms_test = unittest.make(
    _by_platform_uses_default_for_undeclared_platforms_test,
)

def _for_targets_shares_one_default_across_importers_test(ctx):
    env = unittest.begin(ctx)

    # Two packages with different declared macOS minimums import the same
    # package, which declares none. That package gets one version from the
    # default whoever imports it, so it's built in one configuration, and its
    # importers are raised to it as SwiftPM does.
    defaults = {"macos": "15.0"}
    shared = minimum_os_versions.new_exported(minimum_os_versions.for_targets(
        struct(
            name = "swift-shared",
            dependencies = [],
            platforms = [],
            products = [struct(name = "Shared", targets = ["Shared"])],
            targets = [_target("Shared")],
        ),
        defaults = defaults,
    ))
    asserts.equals(env, "15.0", shared["products"]["Shared"]["macos"])

    def _importer(name, macos):
        return minimum_os_versions.for_targets(
            struct(
                name = name,
                dependencies = [_SHARED],
                platforms = [_macos(macos)],
                products = [struct(name = name, targets = [name])],
                targets = [
                    _target(name, [_product_dep("Shared", "swift-shared")]),
                ],
            ),
            {"swift-shared": shared},
            defaults = defaults,
        )

    asserts.equals(
        env,
        "15.0",
        _importer("Low", "12.0").targets["Low"]["macos"],
    )
    asserts.equals(
        env,
        "16.0",
        _importer("High", "16.0").targets["High"]["macos"],
    )

    return unittest.end(env)

for_targets_shares_one_default_across_importers_test = unittest.make(
    _for_targets_shares_one_default_across_importers_test,
)

def _validate_defaults_test(ctx):
    env = unittest.begin(ctx)

    asserts.equals(env, None, minimum_os_versions.validate_defaults({}))
    asserts.equals(env, None, minimum_os_versions.validate_defaults(
        {"ios": "12.0", "macos": "15.0"},
    ))
    asserts.equals(
        env,
        "The macos minimum OS default 10.12 is below SwiftPM's oldest " +
        "supported version, 10.13.",
        minimum_os_versions.validate_defaults({"macos": "10.12"}),
    )
    asserts.equals(
        env,
        "Unknown platform 'linux' in the minimum OS defaults; expected one " +
        "of: ios, macos, tvos, visionos, watchos.",
        minimum_os_versions.validate_defaults({"linux": "1.0"}),
    )

    return unittest.end(env)

validate_defaults_test = unittest.make(_validate_defaults_test)

def _effective_defaults_test(ctx):
    env = unittest.begin(ctx)

    sdk = {"ios": "15.0", "macos": "12.0", "watchos": "3.0"}

    # Override set: it wins over the SDK minimum.
    asserts.equals(
        env,
        {"ios": "15.0", "macos": "15.0"},
        minimum_os_versions.effective_defaults({"macos": "15.0"}, sdk),
    )

    # Unset with an SDK detected: the SDK minimum, but never below SwiftPM's
    # fallback (watchOS 3.0 < 4.0 isn't used).
    asserts.equals(
        env,
        {"ios": "15.0", "macos": "12.0"},
        minimum_os_versions.effective_defaults({}, sdk),
    )

    # Unset without Xcode: nothing, so SwiftPM's fallbacks apply.
    asserts.equals(env, {}, minimum_os_versions.effective_defaults({}, {}))
    actual = minimum_os_versions.by_platform(
        _pkg_info(platforms = [_ios("13.0")]),
        defaults = minimum_os_versions.effective_defaults({}, {}),
    )
    asserts.equals(env, "13.0", actual["ios"])
    asserts.equals(env, "10.13", actual["macos"])

    return unittest.end(env)

effective_defaults_test = unittest.make(_effective_defaults_test)

def _transition_attrs_marks_defaulted_platforms_test(ctx):
    env = unittest.begin(ctx)

    # A package declaring macOS 13 imports SwiftProtobuf, which declares no
    # macOS, under a default of 15: both are at 15 (the importer raised, as
    # SwiftPM does), and both mark macOS as defaulted, since their
    # declarations alone ask for 10.13 and 13.
    defaults = {"macos": "15.0"}
    protobuf = minimum_os_versions.for_targets(
        struct(
            name = "swift-shared",
            dependencies = [],
            platforms = [],
            products = [struct(name = "Shared", targets = ["Shared"])],
            targets = [_target("Shared")],
        ),
        defaults = defaults,
    )
    importer = minimum_os_versions.for_targets(
        struct(
            name = "Isomer",
            dependencies = [_SHARED],
            platforms = [_macos("13.0")],
            products = [struct(name = "Isomer", targets = ["Isomer"])],
            targets = [
                _target("Isomer", [_product_dep("Shared", "swift-shared")]),
            ],
        ),
        {"swift-shared": minimum_os_versions.new_exported(protobuf)},
        defaults = defaults,
    )
    for effective, name in [(protobuf, "Shared"), (importer, "Isomer")]:
        attrs = minimum_os_versions.transition_attrs(
            effective.targets[name],
            effective.floor.targets[name],
        )
        asserts.equals(env, "15.0", attrs["macos_minimum_os"], name)
        asserts.equals(env, ["macos"], attrs["defaulted_minimum_os"], name)

    # Without defaults nothing is marked, so generated BUILD files don't
    # change.
    plain = minimum_os_versions.for_targets(struct(
        name = "Isomer",
        dependencies = [],
        platforms = [_macos("13.0")],
        products = [],
        targets = [_target("Isomer")],
    ))
    attrs = minimum_os_versions.transition_attrs(
        plain.targets["Isomer"],
        plain.floor.targets["Isomer"],
    )
    asserts.false(env, "defaulted_minimum_os" in attrs)

    return unittest.end(env)

transition_attrs_marks_defaulted_platforms_test = unittest.make(
    _transition_attrs_marks_defaulted_platforms_test,
)

def _to_starlark_test(ctx):
    env = unittest.begin(ctx)

    pkg_info = struct(
        name = "swift-game",
        dependencies = [_SHARED],
        platforms = [_macos("12.0")],
        products = [struct(name = "Game", targets = ["Game"])],
        targets = [
            _target("Game"),
            struct(name = "GameTests", type = "test", dependencies = []),
        ],
    )
    actual = minimum_os_versions.to_starlark(
        pkg_info,
        dep_repo_names = {"swift-shared": "rspm++swift_deps+swiftpkg_swift_shared"},
        defaults = {"ios": "15.0"},
    )
    expected = """\
load("@rules_swift_package_manager//swiftpkg/internal:minimum_os_wrappers.bzl", "minimum_os_wrappers")
load("@@rspm++swift_deps+swiftpkg_swift_shared//:minimum_os_versions.bzl", dep_0 = "MINIMUM_OS_VERSIONS")

_WRAPPERS = minimum_os_wrappers.new(
    pkg_info = struct(
        name = "swift-game",
        dependencies = [struct(identity = "swift-shared", name = "swift-shared")],
        platforms = [struct(name = "macos", version = "12.0")],
        products = [struct(name = "Game", targets = ["Game"])],
        targets = [struct(dependencies = [], name = "Game", type = "regular")],
    ),
    dep_versions = {
        "swift-shared": dep_0,
    },
    defaults = {"ios": "15.0"},
)

MINIMUM_OS_VERSIONS = _WRAPPERS.exported
spm_minimum_os_binary = _WRAPPERS.binary
spm_minimum_os_target = _WRAPPERS.target
spm_minimum_os_test = _WRAPPERS.test
"""
    asserts.equals(env, expected, actual)

    return unittest.end(env)

to_starlark_test = unittest.make(_to_starlark_test)

def minimum_os_versions_test_suite():
    return unittest.suite(
        "minimum_os_versions_tests",
        transition_attrs_uses_declared_versions_test,
        transition_attrs_uses_fallbacks_for_omitted_platforms_test,
        fallback_accepts_package_description_spelling_test,
        by_platform_raises_to_dependency_versions_test,
        by_platform_never_lowers_declared_versions_test,
        by_platform_propagates_through_chain_test,
        by_platform_takes_maximum_across_diamond_test,
        by_platform_uses_dependency_fallback_when_platform_absent_test,
        by_platform_adopts_platform_declared_only_by_dependency_test,
        by_platform_ignores_unsupported_dependency_platforms_test,
        by_platform_clamps_declared_below_fallback_to_fallback_test,
        by_platform_keeps_declared_above_fallback_test,
        is_higher_compares_numerically_test,
        for_targets_raises_only_importing_targets_test,
        for_targets_uses_package_maximum_for_unknown_product_test,
        for_targets_respects_dependency_platform_conditions_test,
        by_platform_uses_default_for_undeclared_platforms_test,
        for_targets_shares_one_default_across_importers_test,
        validate_defaults_test,
        transition_attrs_marks_defaulted_platforms_test,
        effective_defaults_test,
        to_starlark_test,
    )
