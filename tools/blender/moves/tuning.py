"""Game tuning numbers for the clip builders (issue #719 item 7).

A clip whose timing or speed has to match gameplay reads the number from the
game's own data instead of keeping a copy, so changing the .tres and rebuilding
keeps the clip in step:

    tuning.value("data/players/qb_drop_tuning.tres", "scramble_clip_base_mps")

Godot leaves a field out of a .tres while it equals the script's default, so a
missing field falls back to the `@export var name: type = default` line of the
resource's script. Only plain numbers and bools are read. const_value() reads a
`const NAME := number` line from a GDScript file, for timings the game keeps in
code.
"""
import os
import re

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))

_NUMBER = r"(-?[0-9][0-9.eE+-]*|true|false)"


def _path(res_or_rel):
    rel = res_or_rel[len("res://"):] if res_or_rel.startswith("res://") else res_or_rel
    return os.path.join(ROOT, rel)


def _scalar(text):
    if text in ("true", "false"):
        return text == "true"
    f = float(text)
    return int(f) if re.fullmatch(r"-?[0-9]+", text) else f


def _resource_section(text):
    """The lines of the .tres's [resource] block (the top-level resource)."""
    m = re.search(r"^\[resource\]\s*$(.*?)(?=^\[|\Z)", text, re.M | re.S)
    if m is None:
        raise ValueError("no [resource] section")
    return m.group(1)


def value(tres, field):
    """A number (or bool) field of the .tres's top-level resource."""
    text = open(_path(tres)).read()
    m = re.search(r"^%s\s*=\s*%s\s*$" % (re.escape(field), _NUMBER), _resource_section(text), re.M)
    if m:
        return _scalar(m.group(1))
    # Not written: the field is at its script default.
    script = re.search(r'^script\s*=\s*ExtResource\("([^"]+)"\)', _resource_section(text), re.M)
    if script is None:
        raise KeyError("%s: %s is not set and the resource has no script" % (tres, field))
    ext = re.search(r'^\[ext_resource[^\]]*path="([^"]+)"[^\]]*id="%s"' % re.escape(script.group(1)),
                    text, re.M)
    if ext is None:
        ext = re.search(r'^\[ext_resource[^\]]*id="%s"[^\]]*path="([^"]+)"' % re.escape(script.group(1)),
                        text, re.M)
    gd = open(_path(ext.group(1))).read()
    m = re.search(r"^@export\S*\s+var\s+%s\s*(?::\s*\w+)?\s*=\s*%s" % (re.escape(field), _NUMBER), gd, re.M)
    if m is None:
        raise KeyError("%s: no %s in the .tres or a default in %s" % (tres, field, ext.group(1)))
    return _scalar(m.group(1))


def const_value(gd, name):
    """A `const NAME := number` (or `const NAME: float = number`) of a GDScript file."""
    text = open(_path(gd)).read()
    m = re.search(r"^const\s+%s\s*(?::\s*\w+)?\s*:?=\s*%s" % (re.escape(name), _NUMBER), text, re.M)
    if m is None:
        raise KeyError("%s: no const %s" % (gd, name))
    return _scalar(m.group(1))
