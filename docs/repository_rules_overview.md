<!-- Generated with Stardoc, Do Not Edit! -->
# Repository Rules


The rules described below are used to build Swift packages and make their
products and targets available as Bazel targets.


On this page:

  * [local_swift_package](#local_swift_package)
  * [swift_package](#swift_package)
  * [registry_swift_package](#registry_swift_package)


<a id="local_swift_package"></a>

## local_swift_package

<pre>
load("@rules_swift_package_manager//swiftpkg:defs.bzl", "local_swift_package")

local_swift_package(<a href="#local_swift_package-name">name</a>, <a href="#local_swift_package-bazel_package_name">bazel_package_name</a>, <a href="#local_swift_package-bazel_target_mods">bazel_target_mods</a>, <a href="#local_swift_package-binary_target_deps">binary_target_deps</a>, <a href="#local_swift_package-build_file">build_file</a>,
                    <a href="#local_swift_package-dep_module_aliases">dep_module_aliases</a>, <a href="#local_swift_package-desc_manifest">desc_manifest</a>, <a href="#local_swift_package-dump_manifest">dump_manifest</a>, <a href="#local_swift_package-module_aliases">module_aliases</a>, <a href="#local_swift_package-package_repos">package_repos</a>,
                    <a href="#local_swift_package-path">path</a>, <a href="#local_swift_package-slice_dir">slice_dir</a>, <a href="#local_swift_package-swift_version">swift_version</a>, <a href="#local_swift_package-swift_version_mismatch">swift_version_mismatch</a>, <a href="#local_swift_package-system_sdk_deps">system_sdk_deps</a>,
                    <a href="#local_swift_package-target_deps">target_deps</a>)
</pre>

Used to build a local Swift package.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="local_swift_package-name"></a>name |  A unique name for this repository.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="local_swift_package-bazel_package_name"></a>bazel_package_name |  The short name for the Swift package's Bazel repository.   | String | optional |  `""`  |
| <a id="local_swift_package-bazel_target_mods"></a>bazel_target_mods |  A JSON `string` describing buildozer-style modifications that are applied to the declarations in the generated `BUILD.bazel` file. Set by the `swift_deps.bazel_target_set_*`, `swift_deps.bazel_target_set_select_*`, `swift_deps.bazel_target_add` and `swift_deps.bazel_target_add_select` tags; direct users should prefer that typed API.   | String | optional |  `""`  |
| <a id="local_swift_package-binary_target_deps"></a>binary_target_deps |  Effective binary-target dependency inference setting. Reserved; does not generate dependencies yet.   | Boolean | optional |  `False`  |
| <a id="local_swift_package-build_file"></a>build_file |  When used, the provided BUILD file will be used instead of generating one. In an alias repository, only the targets that this file declares with a literal `name = "..."` get aliases; names that a macro computes are not seen.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="local_swift_package-dep_module_aliases"></a>dep_module_aliases |  A JSON string mapping package identities to their module alias mappings (SE-0339), e.g. `{"swift-log": {"Logging": "SwiftLog"}}`. A Swift target in this package is compiled with `-module-alias <key>=<value>` for the aliases of every package identity this package directly depends on, so its sources can keep importing the original module name. Set by the `swift_deps` bzlmod extension from the aliases declared in the root package manifest.   | String | optional |  `""`  |
| <a id="local_swift_package-desc_manifest"></a>desc_manifest |  The cached `swift package describe` JSON (`desc.json`) for this package in the slice.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="local_swift_package-dump_manifest"></a>dump_manifest |  The cached `swift package dump-package` JSON (`dump.json`) for this package in the slice. The package is read from the cached manifests; Swift Package Manager never runs while Bazel loads.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="local_swift_package-module_aliases"></a>module_aliases |  Mapping of Swift module names defined by this package to replacement module names (SE-0339). A Swift target whose module name matches a key is compiled with the value as its module name, and every generated Swift target in this package is compiled with `-module-alias <key>=<value>` so package sources can keep importing the original name. Bazel targets outside the package graph must import the replacement name. Use this to resolve module name collisions with same-named modules elsewhere in the build (e.g. when using explicit module maps).   | <a href="https://bazel.build/rules/lib/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="local_swift_package-package_repos"></a>package_repos |  A JSON file listing the Bazel repository names of every Swift package declared alongside this one (`{"repo_names": [...]}`). When set, this package's generated targets build against the highest minimum OS version found among the package's own platform declarations and the effective versions of the packages it depends on, matching `swift build`. Set by the `swift_deps` bzlmod extension; when unset only the package's own declarations are used.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="local_swift_package-path"></a>path |  The path to the local Swift package directory. This can be an absolute path or a path relative to the workspace root. The `swift_deps` module extension stores a workspace-relative path here whenever the package is inside the workspace root so that the lock file remains portable across machines.   | String | required |  |
| <a id="local_swift_package-slice_dir"></a>slice_dir |  The workspace-relative slice directory, used in the Swift version check message.   | String | required |  |
| <a id="local_swift_package-swift_version"></a>swift_version |  The slice's `swift_version.txt`, the Swift version the manifests were cached with.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="local_swift_package-swift_version_mismatch"></a>swift_version_mismatch |  What the Swift version check does when the build's Swift differs from the one in `swift_version`. The slices of a dependency module use `warning`, since the root module cannot regenerate them.   | String | optional |  `"error"`  |
| <a id="local_swift_package-system_sdk_deps"></a>system_sdk_deps |  Effective SDK dependency inference setting. Reserved; does not generate dependencies yet.   | Boolean | optional |  `False`  |
| <a id="local_swift_package-target_deps"></a>target_deps |  Additional dependencies to add to generated targets. Keys are Swift package target names, which are mapped to generated implementation target names. If a key already contains `.rspm`, it is matched as a generated target name unchanged. Values may be Bazel label strings or Swift package target names. Bare value strings and local label strings such as `OtherTarget` or `:OtherTarget` are mapped to generated target labels such as `:OtherTarget.rspm` when they match Swift package targets in the same generated BUILD package. Values that contain `.rspm`, external labels, cross-package labels, and local labels that do not match package targets are emitted unchanged.   | <a href="https://bazel.build/rules/lib/dict">Dictionary: String -> List of strings</a> | optional |  `{}`  |


<a id="registry_swift_package"></a>

## registry_swift_package

<pre>
load("@rules_swift_package_manager//swiftpkg:defs.bzl", "registry_swift_package")

registry_swift_package(<a href="#registry_swift_package-name">name</a>, <a href="#registry_swift_package-bazel_package_name">bazel_package_name</a>, <a href="#registry_swift_package-bazel_target_mods">bazel_target_mods</a>, <a href="#registry_swift_package-binary_target_deps">binary_target_deps</a>, <a href="#registry_swift_package-build_file">build_file</a>,
                       <a href="#registry_swift_package-dep_module_aliases">dep_module_aliases</a>, <a href="#registry_swift_package-desc_manifest">desc_manifest</a>, <a href="#registry_swift_package-dump_manifest">dump_manifest</a>, <a href="#registry_swift_package-id">id</a>, <a href="#registry_swift_package-make_files_read_only">make_files_read_only</a>,
                       <a href="#registry_swift_package-module_aliases">module_aliases</a>, <a href="#registry_swift_package-netrc">netrc</a>, <a href="#registry_swift_package-package_repos">package_repos</a>, <a href="#registry_swift_package-registries">registries</a>, <a href="#registry_swift_package-resolved">resolved</a>, <a href="#registry_swift_package-slice_dir">slice_dir</a>,
                       <a href="#registry_swift_package-swift_version">swift_version</a>, <a href="#registry_swift_package-swift_version_mismatch">swift_version_mismatch</a>, <a href="#registry_swift_package-system_sdk_deps">system_sdk_deps</a>, <a href="#registry_swift_package-target_deps">target_deps</a>, <a href="#registry_swift_package-version">version</a>)
</pre>

Used to download and build an external Swift package from a registry.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="registry_swift_package-name"></a>name |  A unique name for this repository.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="registry_swift_package-bazel_package_name"></a>bazel_package_name |  The short name for the Swift package's Bazel repository.   | String | optional |  `""`  |
| <a id="registry_swift_package-bazel_target_mods"></a>bazel_target_mods |  A JSON `string` describing buildozer-style modifications that are applied to the declarations in the generated `BUILD.bazel` file. Set by the `swift_deps.bazel_target_set_*`, `swift_deps.bazel_target_set_select_*`, `swift_deps.bazel_target_add` and `swift_deps.bazel_target_add_select` tags; direct users should prefer that typed API.   | String | optional |  `""`  |
| <a id="registry_swift_package-binary_target_deps"></a>binary_target_deps |  Effective binary-target dependency inference setting. Reserved; does not generate dependencies yet.   | Boolean | optional |  `False`  |
| <a id="registry_swift_package-build_file"></a>build_file |  When used, the provided BUILD file will be used instead of generating one. In an alias repository, only the targets that this file declares with a literal `name = "..."` get aliases; names that a macro computes are not seen.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="registry_swift_package-dep_module_aliases"></a>dep_module_aliases |  A JSON string mapping package identities to their module alias mappings (SE-0339), e.g. `{"swift-log": {"Logging": "SwiftLog"}}`. A Swift target in this package is compiled with `-module-alias <key>=<value>` for the aliases of every package identity this package directly depends on, so its sources can keep importing the original module name. Set by the `swift_deps` bzlmod extension from the aliases declared in the root package manifest.   | String | optional |  `""`  |
| <a id="registry_swift_package-desc_manifest"></a>desc_manifest |  The cached `swift package describe` JSON (`desc.json`) for this package in the slice.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="registry_swift_package-dump_manifest"></a>dump_manifest |  The cached `swift package dump-package` JSON (`dump.json`) for this package in the slice. The package is read from the cached manifests; Swift Package Manager never runs while Bazel loads.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="registry_swift_package-id"></a>id |  The package identifier.   | String | required |  |
| <a id="registry_swift_package-make_files_read_only"></a>make_files_read_only |  Whether to make files in the fetched Swift package read-only. This helps prevent accidental edits when external repositories are exposed by tools such as `rules_xcodeproj`.   | Boolean | optional |  `False`  |
| <a id="registry_swift_package-module_aliases"></a>module_aliases |  Mapping of Swift module names defined by this package to replacement module names (SE-0339). A Swift target whose module name matches a key is compiled with the value as its module name, and every generated Swift target in this package is compiled with `-module-alias <key>=<value>` so package sources can keep importing the original name. Bazel targets outside the package graph must import the replacement name. Use this to resolve module name collisions with same-named modules elsewhere in the build (e.g. when using explicit module maps).   | <a href="https://bazel.build/rules/lib/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="registry_swift_package-netrc"></a>netrc |  A `.netrc` file that contains authentication credentials used for fetching Swift packages and or binary artifacts.<br><br>When provided, this file will be passed to Swift Package Manager commands using the `--netrc-file` flag during package resolution and updates.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="registry_swift_package-package_repos"></a>package_repos |  A JSON file listing the Bazel repository names of every Swift package declared alongside this one (`{"repo_names": [...]}`). When set, this package's generated targets build against the highest minimum OS version found among the package's own platform declarations and the effective versions of the packages it depends on, matching `swift build`. Set by the `swift_deps` bzlmod extension; when unset only the package's own declarations are used.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="registry_swift_package-registries"></a>registries |  A `registries.json` file that defines the configured Swift package registries.<br><br>The `registries.json` file is used when resolving Swift packages from a Swift package registry. It is created by Swift Package Manager when using the `swift package-registry` commands.<br><br>The `@swift_package` targets link this file into the `config_path` directory defined in the `configure_swift_package` tag.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="registry_swift_package-resolved"></a>resolved |  A `Package.resolved`, used to de-duplicate dependency identities when `use_registry_identity_for_scm` or `replace_scm_with_registry` is enabled in `configure_swift_package`.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="registry_swift_package-slice_dir"></a>slice_dir |  The workspace-relative slice directory, used in the Swift version check message.   | String | required |  |
| <a id="registry_swift_package-swift_version"></a>swift_version |  The slice's `swift_version.txt`, the Swift version the manifests were cached with.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="registry_swift_package-swift_version_mismatch"></a>swift_version_mismatch |  What the Swift version check does when the build's Swift differs from the one in `swift_version`. The slices of a dependency module use `warning`, since the root module cannot regenerate them.   | String | optional |  `"error"`  |
| <a id="registry_swift_package-system_sdk_deps"></a>system_sdk_deps |  Effective SDK dependency inference setting. Reserved; does not generate dependencies yet.   | Boolean | optional |  `False`  |
| <a id="registry_swift_package-target_deps"></a>target_deps |  Additional dependencies to add to generated targets. Keys are Swift package target names, which are mapped to generated implementation target names. If a key already contains `.rspm`, it is matched as a generated target name unchanged. Values may be Bazel label strings or Swift package target names. Bare value strings and local label strings such as `OtherTarget` or `:OtherTarget` are mapped to generated target labels such as `:OtherTarget.rspm` when they match Swift package targets in the same generated BUILD package. Values that contain `.rspm`, external labels, cross-package labels, and local labels that do not match package targets are emitted unchanged.   | <a href="https://bazel.build/rules/lib/dict">Dictionary: String -> List of strings</a> | optional |  `{}`  |
| <a id="registry_swift_package-version"></a>version |  The package version.   | String | required |  |


<a id="swift_package"></a>

## swift_package

<pre>
load("@rules_swift_package_manager//swiftpkg:defs.bzl", "swift_package")

swift_package(<a href="#swift_package-name">name</a>, <a href="#swift_package-bazel_package_name">bazel_package_name</a>, <a href="#swift_package-bazel_target_mods">bazel_target_mods</a>, <a href="#swift_package-binary_target_deps">binary_target_deps</a>, <a href="#swift_package-branch">branch</a>, <a href="#swift_package-build_file">build_file</a>,
              <a href="#swift_package-commit">commit</a>, <a href="#swift_package-dep_module_aliases">dep_module_aliases</a>, <a href="#swift_package-desc_manifest">desc_manifest</a>, <a href="#swift_package-dump_manifest">dump_manifest</a>, <a href="#swift_package-init_submodules">init_submodules</a>,
              <a href="#swift_package-make_files_read_only">make_files_read_only</a>, <a href="#swift_package-module_aliases">module_aliases</a>, <a href="#swift_package-netrc">netrc</a>, <a href="#swift_package-package_repos">package_repos</a>, <a href="#swift_package-patch_args">patch_args</a>, <a href="#swift_package-patch_cmds">patch_cmds</a>,
              <a href="#swift_package-patch_cmds_win">patch_cmds_win</a>, <a href="#swift_package-patch_tool">patch_tool</a>, <a href="#swift_package-patches">patches</a>, <a href="#swift_package-publicly_expose_all_targets">publicly_expose_all_targets</a>,
              <a href="#swift_package-recursive_init_submodules">recursive_init_submodules</a>, <a href="#swift_package-remote">remote</a>, <a href="#swift_package-shallow_since">shallow_since</a>, <a href="#swift_package-slice_dir">slice_dir</a>, <a href="#swift_package-swift_version">swift_version</a>,
              <a href="#swift_package-swift_version_mismatch">swift_version_mismatch</a>, <a href="#swift_package-system_sdk_deps">system_sdk_deps</a>, <a href="#swift_package-tag">tag</a>, <a href="#swift_package-target_deps">target_deps</a>, <a href="#swift_package-verbose">verbose</a>, <a href="#swift_package-version">version</a>)
</pre>

Used to download and build an external Swift package.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="swift_package-name"></a>name |  A unique name for this repository.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="swift_package-bazel_package_name"></a>bazel_package_name |  The short name for the Swift package's Bazel repository.   | String | optional |  `""`  |
| <a id="swift_package-bazel_target_mods"></a>bazel_target_mods |  A JSON `string` describing buildozer-style modifications that are applied to the declarations in the generated `BUILD.bazel` file. Set by the `swift_deps.bazel_target_set_*`, `swift_deps.bazel_target_set_select_*`, `swift_deps.bazel_target_add` and `swift_deps.bazel_target_add_select` tags; direct users should prefer that typed API.   | String | optional |  `""`  |
| <a id="swift_package-binary_target_deps"></a>binary_target_deps |  Effective binary-target dependency inference setting. Reserved; does not generate dependencies yet.   | Boolean | optional |  `False`  |
| <a id="swift_package-branch"></a>branch |  branch in the remote repository to checked out. Precisely one of branch, tag, or commit must be specified.   | String | optional |  `""`  |
| <a id="swift_package-build_file"></a>build_file |  When used, the provided BUILD file will be used instead of generating one. In an alias repository, only the targets that this file declares with a literal `name = "..."` get aliases; names that a macro computes are not seen.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="swift_package-commit"></a>commit |  The commit or revision to download from version control.   | String | required |  |
| <a id="swift_package-dep_module_aliases"></a>dep_module_aliases |  A JSON string mapping package identities to their module alias mappings (SE-0339), e.g. `{"swift-log": {"Logging": "SwiftLog"}}`. A Swift target in this package is compiled with `-module-alias <key>=<value>` for the aliases of every package identity this package directly depends on, so its sources can keep importing the original module name. Set by the `swift_deps` bzlmod extension from the aliases declared in the root package manifest.   | String | optional |  `""`  |
| <a id="swift_package-desc_manifest"></a>desc_manifest |  The cached `swift package describe` JSON (`desc.json`) for this package in the slice.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="swift_package-dump_manifest"></a>dump_manifest |  The cached `swift package dump-package` JSON (`dump.json`) for this package in the slice. The package is read from the cached manifests; Swift Package Manager never runs while Bazel loads.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="swift_package-init_submodules"></a>init_submodules |  Whether to clone submodules in the repository.   | Boolean | optional |  `False`  |
| <a id="swift_package-make_files_read_only"></a>make_files_read_only |  Whether to make files in the fetched Swift package read-only. This helps prevent accidental edits when external repositories are exposed by tools such as `rules_xcodeproj`.   | Boolean | optional |  `False`  |
| <a id="swift_package-module_aliases"></a>module_aliases |  Mapping of Swift module names defined by this package to replacement module names (SE-0339). A Swift target whose module name matches a key is compiled with the value as its module name, and every generated Swift target in this package is compiled with `-module-alias <key>=<value>` so package sources can keep importing the original name. Bazel targets outside the package graph must import the replacement name. Use this to resolve module name collisions with same-named modules elsewhere in the build (e.g. when using explicit module maps).   | <a href="https://bazel.build/rules/lib/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="swift_package-netrc"></a>netrc |  A `.netrc` file for authentication when downloading binary artifacts.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="swift_package-package_repos"></a>package_repos |  A JSON file listing the Bazel repository names of every Swift package declared alongside this one (`{"repo_names": [...]}`). When set, this package's generated targets build against the highest minimum OS version found among the package's own platform declarations and the effective versions of the packages it depends on, matching `swift build`. Set by the `swift_deps` bzlmod extension; when unset only the package's own declarations are used.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="swift_package-patch_args"></a>patch_args |  The arguments given to the patch tool. Defaults to -p0, however -p1 will usually be needed for patches generated by git. If multiple -p arguments are specified, the last one will take effect.If arguments other than -p are specified, Bazel will fall back to use patch command line tool instead of the Bazel-native patch implementation. When falling back to patch command line tool and patch_tool attribute is not specified, `patch` will be used.   | List of strings | optional |  `["-p0"]`  |
| <a id="swift_package-patch_cmds"></a>patch_cmds |  Sequence of Bash commands to be applied on Linux/Macos after patches are applied.   | List of strings | optional |  `[]`  |
| <a id="swift_package-patch_cmds_win"></a>patch_cmds_win |  Sequence of Powershell commands to be applied on Windows after patches are applied. If this attribute is not set, patch_cmds will be executed on Windows, which requires Bash binary to exist.   | List of strings | optional |  `[]`  |
| <a id="swift_package-patch_tool"></a>patch_tool |  The patch(1) utility to use. If this is specified, Bazel will use the specified patch tool instead of the Bazel-native patch implementation.   | String | optional |  `""`  |
| <a id="swift_package-patches"></a>patches |  A list of files that are to be applied as patches after extracting the archive. By default, it uses the Bazel-native patch implementation which doesn't support fuzz match and binary patch, but Bazel will fall back to use patch command line tool if `patch_tool` attribute is specified or there are arguments other than `-p` in `patch_args` attribute.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="swift_package-publicly_expose_all_targets"></a>publicly_expose_all_targets |  Allows to expose internal build targets required for package compilation. The structure and labels of exposed targets may change in future releases without requiring a major version bump.   | Boolean | optional |  `False`  |
| <a id="swift_package-recursive_init_submodules"></a>recursive_init_submodules |  Whether to clone submodules recursively in the repository.   | Boolean | optional |  `True`  |
| <a id="swift_package-remote"></a>remote |  The version control location from where the repository should be downloaded.   | String | required |  |
| <a id="swift_package-shallow_since"></a>shallow_since |  an optional date, not after the specified commit; the argument is not allowed if a tag is specified (which allows cloning with depth 1). Setting such a date close to the specified commit allows for a more shallow clone of the repository, saving bandwidth and wall-clock time.   | String | optional |  `""`  |
| <a id="swift_package-slice_dir"></a>slice_dir |  The workspace-relative slice directory, used in the Swift version check message.   | String | required |  |
| <a id="swift_package-swift_version"></a>swift_version |  The slice's `swift_version.txt`, the Swift version the manifests were cached with.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="swift_package-swift_version_mismatch"></a>swift_version_mismatch |  What the Swift version check does when the build's Swift differs from the one in `swift_version`. The slices of a dependency module use `warning`, since the root module cannot regenerate them.   | String | optional |  `"error"`  |
| <a id="swift_package-system_sdk_deps"></a>system_sdk_deps |  Effective SDK dependency inference setting. Reserved; does not generate dependencies yet.   | Boolean | optional |  `False`  |
| <a id="swift_package-tag"></a>tag |  tag in the remote repository to checked out. Precisely one of branch, tag, or commit must be specified.   | String | optional |  `""`  |
| <a id="swift_package-target_deps"></a>target_deps |  Additional dependencies to add to generated targets. Keys are Swift package target names, which are mapped to generated implementation target names. If a key already contains `.rspm`, it is matched as a generated target name unchanged. Values may be Bazel label strings or Swift package target names. Bare value strings and local label strings such as `OtherTarget` or `:OtherTarget` are mapped to generated target labels such as `:OtherTarget.rspm` when they match Swift package targets in the same generated BUILD package. Values that contain `.rspm`, external labels, cross-package labels, and local labels that do not match package targets are emitted unchanged.   | <a href="https://bazel.build/rules/lib/dict">Dictionary: String -> List of strings</a> | optional |  `{}`  |
| <a id="swift_package-verbose"></a>verbose |  -   | Boolean | optional |  `False`  |
| <a id="swift_package-version"></a>version |  The resolved version of the package.   | String | optional |  `""`  |


