# Non-root Module Example

This example shows a root module that does not use `rules_swift_package_manager` and depends on a
Bazel module that does.

- `greeter_module` is a Bazel module with a `Package.swift` and one slice, `swift_deps/any`. Its
  `Greeter` library depends on `swift-log`.
- The root module depends on `greeter_module` and never mentions the `swift_deps` extension. The
  `swift-log` repository comes from `greeter_module`'s slice.

## How a module's slices are used

Per Swift package, the root module's slices take precedence. A dependency module's slice provides a
package only when no root slice knows the package. If two dependency modules pin a package
differently and the root module does not declare it, the package fails to fetch with a message that
tells the root module to add the package to its own `Package.swift`.

A Swift version mismatch with a dependency module's slice prints a warning. It does not fail the
build, because the root module cannot regenerate that slice.

## Updating the slice

`@swift_package` manages the slices of the root module only. To regenerate the slice of
`greeter_module`, run the tool from inside it, where it is the root module:

```sh
cd greeter_module
bazel run @swift_package//:cache
```
