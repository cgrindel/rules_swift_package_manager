"""Module for checking which Swift package repositories are declared."""

# The directory, relative to the root of the declared repositories repository,
# that holds one empty file per declared Swift package repository.
_DIRECTORY = "declared"

# The file, at the root of the same repository, that holds the selected
# Xcode's SDK minimum deployment targets.
_SDK_MINIMUM_OS_FILE = "sdk_minimum_os.json"

def _is_declared(repository_ctx, declared_repos_label, repo_name):
    """Reports whether a Swift package repository is declared.

    Referencing a repository that is not declared fails the fetch, so a
    package repository uses this to check a dependency before reading from it.
    The marker is watched even when it is absent, so that the calling
    repository is fetched again if the dependency becomes declared or stops
    being declared.

    Args:
        repository_ctx: A `repository_ctx`.
        declared_repos_label: A `Label` of a file at the root of the
            repository that holds the markers.
        repo_name: The name of the Swift package repository, for example
            `swiftpkg_swift_log`.

    Returns:
        A `bool` that is `True` if the repository is declared.
    """
    marker = repository_ctx.path(declared_repos_label.same_package_label(
        "{}/{}".format(_DIRECTORY, repo_name),
    ))
    repository_ctx.watch(marker)
    return marker.exists

declared_repos = struct(
    DIRECTORY = _DIRECTORY,
    SDK_MINIMUM_OS_FILE = _SDK_MINIMUM_OS_FILE,
    is_declared = _is_declared,
)
