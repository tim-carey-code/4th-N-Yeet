# Where the feel-diff tool may read a reference from and write one to (issue
# #618). The reference numbers must never end up next to tracked files, so a
# path inside the project folder is allowed only under reports/ or _local_ref/,
# which git ignores. Paths outside the project (a private notes repo) are fine.
# docs/decisions/0018-reference-feel-clean-room.md has the rule.
class_name FeelDiffPaths
extends RefCounted

## Folders inside the project that git ignores.
const IGNORED_DIRS: PackedStringArray = ["reports", "_local_ref"]


## Absolute, normalised form of `path`. res:// and user:// are expanded and a
## relative path is taken from `root`.
static func resolve(path: String, root: String) -> String:
	var p := path.replace("\\", "/")
	if p.begins_with("res://") or p.begins_with("user://"):
		p = ProjectSettings.globalize_path(p)
	elif not p.is_absolute_path():
		p = root.path_join(p)
	return p.simplify_path()


## "" when `path` is allowed, otherwise one line saying why not. `what` names the
## option for the message, such as "--against".
static func guard_error(path: String, root: String, what: String) -> String:
	var base := root.replace("\\", "/").simplify_path().trim_suffix("/")
	var abs_path := resolve(path, base)
	if abs_path != base and not abs_path.begins_with(base + "/"):
		return ""
	var rel := abs_path.substr(base.length() + 1)
	for dir in IGNORED_DIRS:
		if rel == dir or rel.begins_with(dir + "/"):
			return ""
	return "%s %s is inside the project but not under reports/ or _local_ref/ (the git-ignored folders); put it there or outside the project" % [what, path]
