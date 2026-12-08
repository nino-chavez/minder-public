#!/bin/zsh
# Renders the tutorial mode from the walkthrough manifest that record-tour.sh wrote:
# an interactive click-through and a 1080x1920 video (render-kit's stock portrait template),
# both recoloured with Minder's asset-catalog colours.
set -euo pipefail
ROOT=${0:A:h:h}
RK=${RENDER_KIT:-$HOME/Workspace/dev/tools/render-kit}
OUT=$ROOT/.artifacts/tour
MANIFEST=$OUT/walkthrough/today.interactive.json
[[ -f $MANIFEST ]] || { echo "no manifest; run scripts/record-tour.sh first"; exit 1; }

python3 $ROOT/scripts/tour/brand-tokens.py --walkthrough-json > $OUT/walkthrough-tokens.json
node $RK/bin/render-kit.mjs walkthrough $MANIFEST --emit interactive \
  --tokens $OUT/walkthrough-tokens.json --out-dir $OUT/tutorial-interactive
node $RK/bin/render-kit.mjs walkthrough $MANIFEST --emit video --canvas 1080x1920 \
  --template portrait --tokens $OUT/walkthrough-tokens.json --out $OUT/tutorial-1080x1920.mp4
