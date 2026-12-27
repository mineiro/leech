#!/bin/sh
# Pictures the app needs that are made from the rendered layers rather than rendered.
# Run from the repository root after rendering either set.
#
# 1. The blood column's wall highlight stopped 40 px short of the bottom, leaving a dark
#    block at the foot whenever blood was shown; it's carried down to the bottom from
#    the original render, kept as assets/jar/liquid_blood_col.orig.png.
# 2. The light look's liquids are the dark set's with their shadows lifted (gamma 1.3 for
#    the blood, 1.24 for the ash), since a bright room lights what sits in it. The
#    bright studio's own liquid renders went grey at the base.
# 3. ash_belly_K.png, K = 0..19: where ash rests on blood, the ash's rounded underside,
#    the strip between the column's flat bottom and the near edge's arc (220 x 16, the
#    lower half of the surface ellipse, antialiased). The ash column is top-anchored, so
#    the rows there depend on its height; its 45-degree stripes repeat every 19.8 rows,
#    so variant K, cut from rows K to K + 16, matches a column of height t when
#    K = round(t mod 19.8).
set -eu
dark=app/assets/jar
light=app/assets/jar-light
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

magick assets/jar/liquid_blood_col.orig.png \( +clone -crop 18x75+0+150 +repage -resize '18x122!' \) \
    -geometry +0+150 -compose over -composite "$dark/liquid_blood_col.png"

for f in liquid_blood_base liquid_blood_col bubble liquid_blood_meniscus; do
    magick "$dark/$f.png" -channel RGB -level 0%,100%,1.3 +channel "$light/$f.png"
done
for f in liquid_trash_base liquid_trash_col liquid_trash_meniscus; do
    magick "$dark/$f.png" -channel RGB -level 0%,100%,1.24 +channel "$light/$f.png"
done

magick -size 1760x128 xc:none -fill white -draw 'ellipse 880,0 880,128 0,180' -resize '220x16!' "$tmp/mask.png"
for set in "$dark" "$light"; do
    for k in $(seq 0 19); do
        magick "$set/liquid_trash_col.png" -crop "220x16+0+$k" +repage "$tmp/mask.png" \
            -compose DstIn -composite "$set/ash_belly_$k.png"
    done
done
