"""Minimum OS wrapper macros for a generated Swift package repository.

Each repository's `minimum_os_versions.bzl` calls `minimum_os_wrappers.new`
(see `minimum_os_versions.to_starlark`).
"""

load(
    ":minimum_os_transition.bzl",
    "spm_minimum_os_binary",
    "spm_minimum_os_target",
    "spm_minimum_os_test",
)
load(":minimum_os_versions.bzl", "minimum_os_versions")

def _new(pkg_info, dep_versions, defaults):
    """Creates the wrapper macros for a package.

    Args:
        pkg_info: A `struct` with the `pkginfos.new` fields that
            `minimum_os_versions.for_targets` reads.
        dep_versions: A `dict` mapping dependency identities to the `dict`
            each dependency exports.
        defaults: A `dict` of versions for platforms the package doesn't
            declare.

    Returns:
        A `struct` with the `exported` versions for dependent packages and a
        macro per wrapper rule. The macros take the name of the package's
        target as `package_target`; other attributes go to the rule.
    """
    effective = minimum_os_versions.for_targets(pkg_info, dep_versions, defaults)

    def _wrap(rule, package_target, attrs):
        rule(**(minimum_os_versions.target_attrs(effective, package_target) | attrs))

    def _binary(package_target, **kwargs):
        _wrap(spm_minimum_os_binary, package_target, kwargs)

    def _target(package_target, **kwargs):
        _wrap(spm_minimum_os_target, package_target, kwargs)

    def _test(package_target, **kwargs):
        _wrap(spm_minimum_os_test, package_target, kwargs)

    return struct(
        binary = _binary,
        exported = minimum_os_versions.new_exported(effective),
        target = _target,
        test = _test,
    )

minimum_os_wrappers = struct(
    new = _new,
)
