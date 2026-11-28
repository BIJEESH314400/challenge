#!/usr/bin/env bash
# Builds assets/models/container-ship-mobile.glb (the ship model used on
# phones with <= 3 GB RAM). The work is done by tool/viewer/optimize-model.mjs:
# deck texture kept at full resolution, other textures max 1024 px, geometry
# NOT simplified (simplifying tore the deck's hazard stripes and the anchor
# chain when zoomed in), meshopt compression.
#
# Requires Node.js. Run from the project root:  bash tool/optimize_model.sh
set -euo pipefail
cd "$(dirname "$0")/viewer"
npm install --no-audit --no-fund
npm run optimize-model
