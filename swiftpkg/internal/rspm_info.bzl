"""Module for the `swift_deps_rspm_info` repository that `swift_deps` declares.

The repository holds, at its root, one empty `declared/<repo_name>` file per
declared Swift package repository and the selected Xcode's SDK minimum
deployment targets in `sdk_minimum_os.json`. It has no list of every package
repository, so that a package repository depends only on the markers of its
own dependencies.
"""

# The directory that holds one empty file per declared Swift package
# repository.
_DECLARED_DIRECTORY = "declared"

# The file that holds the selected Xcode's SDK minimum deployment targets.
_SDK_MINIMUM_OS_FILE = "sdk_minimum_os.json"

def _is_declared(repository_ctx, rspm_info_label, repo_name):
    """Reports whether a Swift package repository is declared.

    Referencing a repository that is not declared fails the fetch, so a
    package repository uses this to check a dependency before reading from it.
    The marker is watched even when it is absent, so that the calling
    repository is fetched again if the dependency becomes declared or stops
    being declared.

    Args:
        repository_ctx: A `repository_ctx`.
        rspm_info_label: A `Label` of a file at the root of the
            `swift_deps_rspm_info` repository.
        repo_name: The name of the Swift package repository, for example
            `swiftpkg_swift_log`.

    Returns:
        A `bool` that is `True` if the repository is declared.
    """
    marker = repository_ctx.path(rspm_info_label.same_package_label(
        "{}/{}".format(_DECLARED_DIRECTORY, repo_name),
    ))
    repository_ctx.watch(marker)
    return marker.exists

def _read_sdk_minimum_os(repository_ctx, rspm_info_label):
    """Reads the SDK minimum deployment targets that `swift_deps` found.

    Args:
        repository_ctx: A `repository_ctx`.
        rspm_info_label: A `Label` of a file at the root of the
            `swift_deps_rspm_info` repository.

    Returns:
        A `dict` mapping platform names to version `string` values; empty
        off macOS or without Xcode.
    """
    return json.decode(repository_ctx.read(
        rspm_info_label.same_package_label(_SDK_MINIMUM_OS_FILE),
    ))

rspm_info = struct(
    DECLARED_DIRECTORY = _DECLARED_DIRECTORY,
    SDK_MINIMUM_OS_FILE = _SDK_MINIMUM_OS_FILE,
    is_declared = _is_declared,
    read_sdk_minimum_os = _read_sdk_minimum_os,
)
