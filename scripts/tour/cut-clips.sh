#!/bin/zsh
# Cuts the hype video's scene clips from the tour recording with render-kit's shared
# `clips` command (contract: tools/render-kit/templates/walkthrough/CONTRACT.md).
# Scene windows live in video/hype/scenes.json, anchored to manifest steps; f4 is a jump
# cut over the tap-to-sheet dead time, f5 plays at 1.4x.
set -euo pipefail
ROOT=${0:A:h:h:h}
RK=${RENDER_KIT:-$HOME/Workspace/dev/tools/render-kit}
TOUR=$ROOT/.artifacts/tour
node $RK/bin/render-kit.mjs clips $TOUR/walkthrough/today.interactive.json \
  --master $TOUR/master.mp4 --spec $ROOT/video/hype/scenes.json --out-dir $ROOT/video/hype/assets/clips
