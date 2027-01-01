"""Tests for `pkginfos` Swift source info and xcprivacy detection."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//swiftpkg/internal:pkginfos.bzl", "pkginfos_testing")
load(":testutils.bzl", "testutils")

_TARGET_PATH = "Sources/MyTarget"
_XCPRIVACY = _TARGET_PATH + "/PrivacyInfo.xcprivacy"

def _new_ctx(find_files):
    """Build a stub repository_ctx with the given files under the target."""
    return testutils.new_stub_repository_ctx(
        "mypkg",
        file_contents = {
            _TARGET_PATH + "/Foo.swift": "",
        },
        find_results = {
            _TARGET_PATH: find_files,
        },
    )

# MARK: - new_swift_src_info_from_sources tests

def _swift_src_info_tools_v5_no_xcprivacy_test(ctx):
    """tools-version < 6.0: xcprivacy must not appear in xcprivacy_files."""
    env = unittest.begin(ctx)

    repository_ctx = _new_ctx([
        _TARGET_PATH + "/Foo.swift",
        _XCPRIVACY,
    ])
    info = pkginfos_testing.new_swift_src_info_from_sources(
        repository_ctx = repository_ctx,
        target_path = _TARGET_PATH,
        sources = ["Foo.swift"],
        implicit_xcprivacy = False,
    )
    asserts.equals(env, [], info.xcprivacy_files, "tools < 6.0: no xcprivacy")

    return unittest.end(env)

swift_src_info_tools_v5_no_xcprivacy_test = unittest.make(
    _swift_src_info_tools_v5_no_xcprivacy_test,
)

def _swift_src_info_tools_v6_xcprivacy_found_test(ctx):
    """tools-version >= 6.0: xcprivacy must appear in xcprivacy_files."""
    env = unittest.begin(ctx)

    repository_ctx = _new_ctx([
        _TARGET_PATH + "/Foo.swift",
        _XCPRIVACY,
    ])
    info = pkginfos_testing.new_swift_src_info_from_sources(
        repository_ctx = repository_ctx,
        target_path = _TARGET_PATH,
        sources = ["Foo.swift"],
        implicit_xcprivacy = True,
    )
    asserts.equals(
        env,
        [_XCPRIVACY],
        info.xcprivacy_files,
        "tools >= 6.0: xcprivacy collected",
    )

    return unittest.end(env)

swift_src_info_tools_v6_xcprivacy_found_test = unittest.make(
    _swift_src_info_tools_v6_xcprivacy_found_test,
)

def _swift_src_info_xcprivacy_not_in_discovered_res_test(ctx):
    """xcprivacy must not appear in discovered_res_files."""
    env = unittest.begin(ctx)

    repository_ctx = _new_ctx([
        _TARGET_PATH + "/Foo.swift",
        _XCPRIVACY,
    ])
    info = pkginfos_testing.new_swift_src_info_from_sources(
        repository_ctx = repository_ctx,
        target_path = _TARGET_PATH,
        sources = ["Foo.swift"],
        implicit_xcprivacy = True,
    )
    asserts.false(
        env,
        _XCPRIVACY in info.discovered_res_files,
        "xcprivacy must not be in discovered_res_files",
    )

    return unittest.end(env)

swift_src_info_xcprivacy_not_in_discovered_res_test = unittest.make(
    _swift_src_info_xcprivacy_not_in_discovered_res_test,
)

def _swift_src_info_excluded_xcprivacy_test(ctx):
    """An excluded xcprivacy must not appear in xcprivacy_files."""
    env = unittest.begin(ctx)

    # Simulate the find command returning no xcprivacy (excluded).
    repository_ctx = _new_ctx([
        _TARGET_PATH + "/Foo.swift",
    ])
    info = pkginfos_testing.new_swift_src_info_from_sources(
        repository_ctx = repository_ctx,
        target_path = _TARGET_PATH,
        sources = ["Foo.swift"],
        implicit_xcprivacy = True,
    )
    asserts.equals(env, [], info.xcprivacy_files, "excluded: no xcprivacy")

    return unittest.end(env)

swift_src_info_excluded_xcprivacy_test = unittest.make(
    _swift_src_info_excluded_xcprivacy_test,
)

# MARK: - _implicit_xcprivacy_resources tests

def _xcprivacy_resources_explicit_declared_test(ctx):
    """Explicitly declared xcprivacy must not be added a second time."""
    env = unittest.begin(ctx)

    to_add, is_only = pkginfos_testing.implicit_xcprivacy_resources(
        declared_paths = [_XCPRIVACY],
        xcprivacy_files = [_XCPRIVACY],
    )
    asserts.equals(env, [], to_add, "already declared: not added")
    asserts.false(env, is_only, "already declared: not only")

    return unittest.end(env)

xcprivacy_resources_explicit_declared_test = unittest.make(
    _xcprivacy_resources_explicit_declared_test,
)

def _xcprivacy_resources_inside_declared_dir_test(ctx):
    """xcprivacy inside a declared resource dir must not be added separately."""
    env = unittest.begin(ctx)

    declared_dir = _TARGET_PATH + "/Resources"
    to_add, is_only = pkginfos_testing.implicit_xcprivacy_resources(
        declared_paths = [declared_dir],
        xcprivacy_files = [declared_dir + "/PrivacyInfo.xcprivacy"],
    )
    asserts.equals(env, [], to_add, "inside declared dir: not added")
    asserts.false(env, is_only, "inside declared dir: not only")

    return unittest.end(env)

xcprivacy_resources_inside_declared_dir_test = unittest.make(
    _xcprivacy_resources_inside_declared_dir_test,
)

def _dependency_name_registry_identity_fallback_test(ctx):
    env = unittest.begin(ctx)
    dep_names_by_id = {"ocmock": "ocmock", "swift-log": "Logging"}

    # `describe` reports the registry identity; `dump-package` knows the source control one.
    dep = pkginfos_testing.new_dependency_from_desc_json_map(
        dep_names_by_id,
        {"identity": "erikdoe.ocmock", "type": "registry"},
    )
    asserts.equals(env, "erikdoe.ocmock", dep.identity)
    asserts.equals(env, "ocmock", dep.name)

    # An identity that `dump-package` knows keeps its (normalized) name.
    dep = pkginfos_testing.new_dependency_from_desc_json_map(
        dep_names_by_id,
        {"identity": "swift-log", "type": "registry"},
    )
    asserts.equals(env, "logging", dep.name)
    return unittest.end(env)

dependency_name_registry_identity_fallback_test = unittest.make(
    _dependency_name_registry_identity_fallback_test,
)

def pkginfos_test_suite(name = "pkginfos_tests"):
    return unittest.suite(
        name,
        swift_src_info_tools_v5_no_xcprivacy_test,
        swift_src_info_tools_v6_xcprivacy_found_test,
        swift_src_info_xcprivacy_not_in_discovered_res_test,
        swift_src_info_excluded_xcprivacy_test,
        xcprivacy_resources_explicit_declared_test,
        xcprivacy_resources_inside_declared_dir_test,
        dependency_name_registry_identity_fallback_test,
    )
