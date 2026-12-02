#!/bin/sh
# Build PartialAnnihilation.love from the repo root (and refresh dist/ for the in-game updater).
cd "$(dirname "$0")/.." || exit 1
if [ "$(cat VERSION)" != "$(sed -n 's/^D.VERSION = "\([^"]*\)".*/\1/p' src/defs.lua)" ]; then
  echo "VERSION and src/defs.lua D.VERSION differ - bump both"; exit 1
fi
rm -f PartialAnnihilation.love
# (zip follows symlinks: a stray link inside src or assets - say src/src pointing back at src -
# ships a second copy of everything, as 0.29.3-0.29.21 did. Refuse to build with one)
LINKS=$(find src assets -type l)
if [ -n "$LINKS" ]; then echo "Symlinks inside src/assets - remove them first:"; echo "$LINKS"; exit 1; fi
zip -9 -r -q PartialAnnihilation.love main.lua conf.lua src assets
mkdir -p dist && cp PartialAnnihilation.love dist/PartialAnnihilation.love
# the browser build (docs/, served by GitHub Pages) loads the same file as game.data; its loader
# (docs/game.js) must know the new size, and a new package id so browsers drop the cached copy
cp PartialAnnihilation.love docs/game.data
python3 - <<'PY'
import os, re, uuid
n = os.path.getsize("docs/game.data")
s = open("docs/game.js").read()
s = re.sub(r'"remote_package_size":\d+', '"remote_package_size":%d' % n, s)
s = re.sub(r'"end":\d+', '"end":%d' % n, s)
s = re.sub(r'"package_uuid":"[^"]+"', '"package_uuid":"%s"' % uuid.uuid4(), s)
open("docs/game.js", "w").write(s)
PY
echo "Built PartialAnnihilation.love v$(cat VERSION) - run with: open -n -a love PartialAnnihilation.love"
