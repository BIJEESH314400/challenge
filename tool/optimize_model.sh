#!/usr/bin/env bash
# Builds the mobile version of the ship model bundled in the app.
#
#   source:  assets/models/container-ship.glb        (supplied, 17.8 MB)
#   output:  assets/models/container-ship-mobile.glb (~6 MB)
#
# Why: the supplied model needs ~442 MB of GPU texture memory
# (14 textures at 2048x2048 + 23 at 1024x1024) and has 577k triangles.
# Entry-level phones (e.g. realme narzo 50i: 2 GB RAM, PowerVR GE8322 GPU)
# can't handle that. All 496 node names are kept, so part selection,
# groups and parts.json keep working.
#
# Steps:
#   1. resize    all textures to max 512x512   -> ~52 MB GPU memory (8x less)
#   2. weld      merge identical vertices      (lets the simplifier work)
#   3. simplify  ~20% fewer triangles, max error 5% of each mesh's size
#   4. meshopt   re-compress geometry (EXT_meshopt_compression)
#
# Requires Node.js. Run from the project root:  bash tool/optimize_model.sh
set -euo pipefail

SRC="assets/models/container-ship.glb"
OUT="assets/models/container-ship-mobile.glb"
TMP="$(mktemp -d)"
GT="npx --yes @gltf-transform/cli@4"

$GT resize   "$SRC"          "$TMP/1.glb" --width 512 --height 512
$GT weld     "$TMP/1.glb"    "$TMP/2.glb"
$GT simplify "$TMP/2.glb"    "$TMP/3.glb" --ratio 0.2 --error 0.05
$GT meshopt  "$TMP/3.glb"    "$OUT" --level medium

rm -rf "$TMP"
echo "Wrote $OUT"
