"""Writes forged cue levels and takes into data/audio/sfx_catalog.tres (#925).

For every forged cue: volume_db from the mix table, and when the cue has more than one take
its stream becomes an AudioStreamRandomizer over the takes (no immediate repeats).
Cues that are not forged (whistles, crowd, barks, UI) are left exactly as they are.
"""
import re

CATALOG = "data/audio/sfx_catalog.tres"
SFX = "res://assets/audio/sfx/"


def wire(levels, path=CATALOG):
	text = open(path).read()
	head, _, rest = text.partition("\n[sub_resource")
	rest = "[sub_resource" + rest
	blocks = re.split(r"\n(?=\[sub_resource|\[resource\])", rest)
	ext = dict((p, i) for p, i in re.findall(r'path="(res://[^"]+)" id="([^"]+)"', head))
	new_ext, randomizers, out = [], [], []

	def ext_id(res_path):
		if res_path not in ext:
			i = "f%d" % (len(ext) + 1)
			ext[res_path] = i
			new_ext.append('[ext_resource type="AudioStream" path="%s" id="%s"]' % (res_path, i))
		return ext[res_path]

	seen = set()
	for b in blocks:
		if b.startswith("[sub_resource type=\"AudioStreamRandomizer\""):
			continue  # rebuilt below
		m = re.search(r'^id = &"([^"]+)"', b, re.M)
		cue_id = m.group(1) if m else None
		if cue_id in levels:
			seen.add(cue_id)
			lv = levels[cue_id]
			first = ext_id(SFX + "%s.wav" % cue_id)
			if lv["takes"] > 1:
				rid = "rand_%s" % cue_id
				lines = ['[sub_resource type="AudioStreamRandomizer" id="%s"]' % rid,
						"streams_count = %d" % lv["takes"]]
				for n in range(lv["takes"]):
					p = SFX + ("%s.wav" % cue_id if n == 0 else "takes/%s_%d.wav" % (cue_id, n + 1))
					lines.append('stream_%d/stream = ExtResource("%s")' % (n, ext_id(p)))
					lines.append("stream_%d/weight = 1.0" % n)
				randomizers.append("\n".join(lines) + "\n")
				stream = 'SubResource("%s")' % rid
			else:
				stream = 'ExtResource("%s")' % first
			b = re.sub(r"^stream = .+$", "stream = " + stream, b, flags=re.M)
			b = re.sub(r"^volume_db = .+$", "volume_db = %s" % lv["volume_db"], b, flags=re.M)
		out.append(b)
	missing = [c for c in levels if c not in seen]
	if missing:
		raise SystemExit("cues not in the catalog (add them first): %s" % ", ".join(missing))
	# Drop ext_resources no cue uses any more.
	body = "\n".join(randomizers) + "\n" + "\n".join(out)
	head_lines = head.rstrip("\n").split("\n") + new_ext
	kept = [ln for ln in head_lines if not ln.startswith("[ext_resource type=\"AudioStream\"")
			or re.search(r'id="([^"]+)"', ln).group(1) in re.findall(r'ExtResource\("([^"]+)"\)', body)]
	with open(path, "w") as f:
		f.write("\n".join(kept) + "\n\n" + body.lstrip("\n"))
