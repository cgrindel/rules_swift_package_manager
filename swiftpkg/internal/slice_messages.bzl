"""Message text shared by the stale-slice rules and generated `select()`s."""

def _stale(slice_dir, config):
    """Returns the message for a stale slice.

    Args:
        slice_dir: The slice directory as a `string`.
        config: The config label of the slice as a `string`.

    Returns:
        The message as a `string`.
    """
    return (
        "slice `{slice_dir}` (config `{config}`) is stale; " +
        "run `bazel run @swift_package//:cache` under flags that select " +
        "that config"
    ).format(slice_dir = slice_dir, config = config)

def _stale_dependency(slice_dir, config, module_name):
    """Returns the message for a stale slice of a dependency module.

    The root module cannot regenerate another module's slice, so the message
    names the way out: declare the package in the root module.

    Args:
        slice_dir: The slice directory as a `string`.
        config: The config label of the slice as a `string`.
        module_name: The name of the module that declares the slice.

    Returns:
        The message as a `string`.
    """
    return (
        "slice `{slice_dir}` (config `{config}`) of module `{module}` is " +
        "stale; report it to the maintainers of `{module}`, or add the " +
        "packages it provides to a `Package.swift` of the root module, " +
        "whose slices take precedence"
    ).format(slice_dir = slice_dir, config = config, module = module_name)

def _conflict(identity, module_names):
    """Returns the message for a package that dependency modules pin differently.

    Args:
        identity: The Swift package identity as a `string`.
        module_names: A `list` of the names of the modules that disagree.

    Returns:
        The message as a `string`.
    """
    return (
        "modules {modules} pin package `{identity}` differently and the " +
        "root module does not declare it; add `{identity}` to a " +
        "`Package.swift` of the root module and generate its slices, " +
        "which take precedence over the slices of other modules"
    ).format(
        identity = identity,
        modules = ", ".join(["`{}`".format(n) for n in module_names]),
    )

def _tool_unavailable():
    """Returns the message for `@swift_package` when the root module has no slices.

    Returns:
        The message as a `string`.
    """
    return (
        "`@swift_package` manages the slices of the root module, and the " +
        "root module declares none; a module can only manage its own " +
        "slices when it is the root module"
    )

def _missing(slice_dir, config, identity):
    """Returns the message for a fresh slice that lacks a package.

    Args:
        slice_dir: The slice directory as a `string`.
        config: The config label of the slice as a `string`.
        identity: The Swift package identity as a `string`.

    Returns:
        The message as a `string`.
    """
    return (
        "package `{identity}` is not in slice `{slice_dir}` " +
        "(config `{config}`); it is only available to the other slices"
    ).format(identity = identity, slice_dir = slice_dir, config = config)

def _no_match(configs):
    """Returns the message for a `select()` that matches no slice.

    Args:
        configs: A `list` of config labels that were tried.

    Returns:
        The message as a `string`.
    """
    return "No slice matches the current configuration; tried: {}".format(
        ", ".join(sorted(configs)),
    )

slice_messages = struct(
    conflict = _conflict,
    stale = _stale,
    stale_dependency = _stale_dependency,
    tool_unavailable = _tool_unavailable,
    missing = _missing,
    no_match = _no_match,
)
