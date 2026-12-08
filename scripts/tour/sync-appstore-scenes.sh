#!/bin/zsh
# The App Store preview reuses the social scenes 2-5, but a scene's root size is fixed in its
# own file (HyperFrames renders it at that size, then the host crops). A symlink rendered the
# 1080-wide layout cropped to 886 (2026-09-24). This copies the scenes with the root stamped
# at 886x1920. Run it after editing any scene, before rendering video/hype-appstore.
set -euo pipefail
ROOT=${0:A:h:h:h}
SRC=$ROOT/video/hype/compositions
DST=$ROOT/video/hype-appstore/compositions
[[ -L $DST ]] && rm $DST
mkdir -p $DST
for f in f2-glance f3-later f4-details f5-control; do
  sed 's/ data-width="1080" data-height="1920"/ data-width="886" data-height="1920"/' $SRC/$f.html > $DST/$f.html
  grep -q 'data-width="886"' $DST/$f.html || { echo "no size stamp in $f"; exit 1; }
done
echo "synced 4 scenes at 886x1920 into $DST"
