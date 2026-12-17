#!/usr/bin/env python3
"""Fetches the pinned CC0 source library for the SFX forge (#925) and checks every hash.

The sources are not stored in this repo. They come from the free-sfx-library collection
(every file CC0 1.0, Public Domain or Unlicense; its LICENSE-NOTES.md and licenses/ folder
list each pack's own licence text), pinned to one commit. Only the files the recipes use
are checked out (sparse checkout), about 60 MB.

  python3 tools/audio/forge/fetch_sources.py   # -> ~/.cache/4ny-sfx-sources/free-sfx-library
  SFX_SOURCES=/somewhere python3 ...           # another place (build.py reads the same variable)
"""
import hashlib
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from dsp import SOURCE_ROOT  # noqa: E402

REPO = "https://github.com/Robj1925/free-sfx-library.git"
COMMIT = "813cc8a0956de622a273504a2d173e1462894e3b"
LOCK = os.path.join(HERE, "sources.lock.json")


def run(*args, cwd=None):
	subprocess.run(args, cwd=cwd, check=True)


def main():
	lock = json.load(open(LOCK))
	if not os.path.isdir(os.path.join(SOURCE_ROOT, ".git")):
		os.makedirs(os.path.dirname(SOURCE_ROOT), exist_ok=True)
		run("git", "clone", "--filter=blob:none", "--no-checkout", REPO, SOURCE_ROOT)
	run("git", "sparse-checkout", "init", "--no-cone", cwd=SOURCE_ROOT)
	paths = ["/LICENSE", "/LICENSE-NOTES.md", "/licenses/"] + ["/" + p for p in lock]
	run("git", "sparse-checkout", "set", *paths, cwd=SOURCE_ROOT)
	run("git", "checkout", "-q", COMMIT, cwd=SOURCE_ROOT)
	bad = []
	for path, digest in lock.items():
		with open(os.path.join(SOURCE_ROOT, path), "rb") as f:
			if hashlib.sha256(f.read()).hexdigest() != digest:
				bad.append(path)
	if bad:
		raise SystemExit("hash mismatch: %s" % ", ".join(bad))
	print("%d source files OK in %s" % (len(lock), SOURCE_ROOT))


if __name__ == "__main__":
	main()
