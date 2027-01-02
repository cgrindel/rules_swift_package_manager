# How to Configure Swift Packages

The defaults work for most projects. This document covers two optional `swift_deps` tags that you
add to your root `MODULE.bazel` when a package needs more.

## Table of Contents

<!-- MARKDOWN TOC: BEGIN -->
* [Configure the `swift package` flags](#configure-the-swift-package-flags)
* [Add dependencies to generated Swift package targets](#add-dependencies-to-generated-swift-package-targets)
<!-- MARKDOWN TOC: END -->

## Configure the `swift package` flags

The `@swift_package` targets apply default flags chosen for Bazel compatibility. To change them, add
a `configure_swift_package` tag:

```starlark
# MODULE.bazel

swift_deps.configure_swift_package(
    cache_path = "spm-cache",
    dependency_caching = False,
    manifest_cache = "none",
    manifest_caching = False,
)
```

Path values must be relative to the workspace root. The flags are part of the cache, so changing
them makes every slice stale until you run `bazel run @swift_package//:cache`.

## Add dependencies to generated Swift package targets

If a generated Swift package target is missing a Bazel dependency, use `configure_package` to append
deps to that generated target.

```bazel
swift_deps.configure_package(
    name = "ExamplePackage",
    target_deps = {
        "ExampleTarget": [
            ":same_build_file_dep",
            "@other_repo//:dep",
            "@//app:main_repo_dep",
        ],
    },
)
```

Keys should usually be Swift package target names without `.rspm`; these map to generated
implementation targets like `ExampleTarget.rspm.__impl`. If a key already contains `.rspm`, it is
matched as a generated target name unchanged.

To change any other attribute on a generated target, see [our document on modifying generated Bazel
targets](modify_generated_bazel_targets.md).
