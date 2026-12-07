"""Module for retrieving info about Objective-C files."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//lib:sets.bzl", "sets")
load("@cgrindel_bazel_starlib//bzllib:defs.bzl", "lists")
load(":apple_builtin.bzl", "apple_builtin")

_at_import = "@import "
_at_import_len = len(_at_import)

def _parse_pound_import(line):
    line_len = len(line)

    # Find the pound sign
    pound_idx = line.find("#")
    if pound_idx < 0:
        return None
    start_idx = pound_idx + 1

    # Find import
    begin_of_import_idx = -1
    for idx in range(start_idx, line_len):
        char = line[idx]
        if char == " " or char == "\t":
            continue
        elif char == "i":
            begin_of_import_idx = idx
            break
        else:
            return None
    if not line[begin_of_import_idx:].startswith("import"):
        return None
    start_idx = begin_of_import_idx + len("import")

    # Find the opening bracket
    open_bracket_idx = -1
    for idx in range(start_idx, line_len):
        char = line[idx]
        if char == " " or char == "\t":
            continue
        elif char == "<":
            open_bracket_idx = idx
            break
        else:
            return None
    if open_bracket_idx < 0:
        return None
    framework_start_idx = open_bracket_idx + 1

    # Find the first slash (/)
    slash_idx = -1
    for idx in range(open_bracket_idx, line_len):
        char = line[idx]
        if char == "/":
            slash_idx = idx
    if slash_idx < 0:
        return None

    return line[framework_start_idx:slash_idx]

def _parse_at_import(line):
    import_idx = line.find(_at_import)
    if import_idx < 0:
        return None
    start_idx = import_idx + _at_import_len
    line_len = len(line)

    framework_start_idx = -1
    framework_end_idx = -1
    for idx in range(start_idx, line_len):
        char = line[idx]
        if char == " " or char == "\t":
            continue
        elif char == ";":
            framework_end_idx = idx
            break
        elif framework_start_idx < 0:
            framework_start_idx = idx

    if framework_start_idx < 0 or framework_end_idx < 0:
        return None
    return line[framework_start_idx:framework_end_idx]

def _parse_for_import(line):
    """Parse a single line of text looking for an import.

    Args:
        line: The line to be parsed as a `string`.

    Returns:
        The name of the import as a `string`, if an import is found.
        Otherwise, it returns `None`.
    """
    if line == None or line == "":
        return None
    framework = _parse_pound_import(line)
    if framework != None:
        return framework
    framework = _parse_at_import(line)
    if framework != None:
        return framework
    return None

def _target_defines(clang_settings, cxx_settings = None):
    """Return the cSettings defines that no other setting can override.

    Names also defined with a condition, in cxxSettings, or via `-D`/`-U` in
    `unsafeFlags` are left out: clang may see a different value for them.

    Args:
        clang_settings: A `struct` as returned by `pkginfos.new_clang_settings`,
            or `None`.
        cxx_settings: A `struct` as returned by `pkginfos.new_clang_settings`
            representing cxxSettings, or `None`.

    Returns:
        A `dict` mapping each define name to its value as a `string` (`"1"` when
        no value is specified).
    """

    # Collect names that other settings can override at build time.
    overriding = {}
    for settings in [clang_settings, cxx_settings]:
        if settings == None:
            continue
        for bs in settings.unsafe_flags:
            for flag in bs.values:
                if flag.startswith("-D") or flag.startswith("-U"):
                    name = flag[2:].partition("=")[0]
                    if name:
                        overriding[name] = True
    if cxx_settings != None:
        for bs in cxx_settings.defines:
            for value in bs.values:
                overriding[value.partition("=")[0]] = True
    if clang_settings != None:
        for bs in clang_settings.defines:
            if bs.condition != None:
                for value in bs.values:
                    overriding[value.partition("=")[0]] = True

    defines = {}
    if clang_settings == None:
        return defines
    for bs in clang_settings.defines:
        if bs.condition != None:
            continue
        for value in bs.values:
            name, sep, define_value = value.partition("=")
            if name in overriding:
                continue
            defines[name] = define_value if sep else "1"
    return defines

def _directive(line):
    """Return `(name, rest)` for a directive line, else `(None, None)`."""
    line = line.strip()
    if not line.startswith("#"):
        return None, None
    line = line[1:].strip()
    for name in ["ifndef", "ifdef", "if", "elif", "else", "endif"]:
        if (line == name or
            line.startswith(name + " ") or
            line.startswith(name + "\t") or
            line.startswith(name + "(")):
            return name, line[len(name):].strip()
    return None, None

def _operand(token, defines):
    """Evaluate one preprocessor token to an integer, or `None` if unknown."""
    negate = False
    for _ in range(len(token)):
        if not token.startswith("!"):
            break
        negate = not negate
        token = token[1:].strip()
    if token.isdigit():
        value = int(token)
    elif token in defines and defines[token].isdigit():
        value = int(defines[token])
    else:
        return None
    return int(value == 0) if negate else value

def _eval_condition(expr, defines):
    """Evaluate defines joined by one of `||`, `&&`, `|`, `&`.

    Args:
        expr: The preprocessor condition expression as a `string`.
        defines: The target's unconditional defines as a `dict` of name to
            value `string`.

    Returns:
        `True` if the condition is known to be true, `False` if known false,
        `None` if the result cannot be determined from `defines` alone.
    """

    for _ in range(len(expr)):
        start = expr.find("/*")
        if start < 0:
            break
        end = expr.find("*/", start + 2)
        if end < 0:
            return None
        expr = expr[:start] + " " + expr[end + 2:]

    if "//" in expr:
        expr = expr[:expr.index("//")]

    # Mixed operators can't be evaluated without precedence, so give up on them.
    ops = [op for op in ["||", "&&", "|", "&"] if op in expr]
    op = ops[0] if ops else "|"
    tokens = expr.split(op)
    if [token for token in tokens if "|" in token or "&" in token]:
        return None

    values = [_operand(token.strip(), defines) for token in tokens]

    if op == "&":
        if None in values:
            return False if 0 in values else None
        result = values[0]
        for value in values[1:]:
            result = result & value
        return result != 0
    if op == "&&":
        if 0 in values:
            return False
        return None if None in values else True

    if [value for value in values if value]:
        return True
    return None if None in values else False

def _active_lines(contents, defines):
    """Return the lines of `contents` outside disabled preprocessor branches.

    Args:
        contents: The source file content as a `string`.
        defines: The target's unconditional defines as a `dict` of name to
            value `string`, as `objc_files.target_defines` returns.

    Returns:
        A `list` of lines from `contents` that are not inside a branch that
        `defines` statically disables.
    """

    lines = []

    # Each entry is [current_branch_value, any_earlier_branch_taken].
    stack = []
    for line in contents.splitlines():
        directive, arg = _directive(line)
        if directive in ["if", "ifdef", "ifndef"]:
            if directive == "if":
                value = _eval_condition(arg, defines)
            elif directive == "ifdef":
                value = True if arg in defines else None
            else:
                value = False if arg in defines else None
            stack.append([value, value])
        elif directive in ["elif", "else"] and stack:
            _, taken = stack[-1]
            if taken == True:
                value = False
            else:
                value = True
                if directive != "else":
                    value = _eval_condition(arg, defines)
                if taken == None and value == True:
                    value = None
            if taken == True or value == True:
                taken = True
            elif taken == None or value == None:
                taken = None
            stack[-1] = [value, taken]
        elif directive == "endif" and stack:
            stack.pop()
        if not [entry for entry in stack if entry[0] == False]:
            lines.append(line)
    return lines

def _collect_imports_for_src(repository_ctx, src_path, defines = {}):
    imports = []
    contents = repository_ctx.read(src_path)
    lines = _active_lines(contents, defines)
    for line in lines:
        imp = _parse_for_import(line)
        if imp != None:
            imports.append(imp)
    return imports

def _collect_src_info(repository_ctx, root_path, srcs, defines = {}):
    """Collect source information for the specified sources.

    Identifies the Apple built-in frameworks imported by the specified source files.
    Provides a list of the other imports.

    Args:
        repository_ctx: An instance of `repository_ctx`.
        root_path: The parent path for the source files as a `string`.
        srcs: A `list` of source file paths relative to the `root_path`.
        defines: Optional.  The target's unconditional defines as a `dict` of
            name to value `string`, as `objc_files.target_defines` returns.
            Imports in branches these defines statically disable are skipped.

    Returns:
        A `struct` as returned by `objc_files.new_src_info()`.
    """

    def _add_to_dict(target_dict, key, value):
        values = target_dict.get(key, [])
        values.append(value)
        target_dict[key] = values

    frameworks = sets.make()
    all_imports = {}
    for src in srcs:
        src_path = paths.join(root_path, src)
        imports = _collect_imports_for_src(repository_ctx, src_path, defines)
        for imp in imports:
            _add_to_dict(all_imports, imp, src)
            if sets.contains(apple_builtin.frameworks.all, imp):
                sets.insert(frameworks, imp)

    return _new_src_info(
        frameworks = sorted(sets.to_list(frameworks)),
        all_imports = all_imports,
    )

def _new_src_info(frameworks = [], all_imports = {}):
    return struct(
        frameworks = frameworks,
        all_imports = all_imports,
    )

def _has_objc_srcs(srcs):
    """Determines whether any of the provide paths are Objective-C files.

    Args:
        srcs: A `list` of file paths (`string`).

    Returns:
        A `bool` indicating whether any of the source files are Objective-C
        files.
    """
    return lists.contains(srcs, lambda x: x.endswith(".m") or x.endswith(".mm"))

objc_files = struct(
    active_lines = _active_lines,
    collect_src_info = _collect_src_info,
    has_objc_srcs = _has_objc_srcs,
    new_src_info = _new_src_info,
    target_defines = _target_defines,
    # Public for testing purposes
    parse_for_import = _parse_for_import,
)
