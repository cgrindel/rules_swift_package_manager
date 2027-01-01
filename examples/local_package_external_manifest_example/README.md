# local_package_external_manifest Example

This example points `swift_deps.from_package` at a `Package.swift` that a repository rule writes
into another repository (`@spm`). The `Package.swift` depends on a local package that the same
repository rule writes next to it.
