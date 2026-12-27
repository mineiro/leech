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
set -eu
dark=app/assets/jar
light=app/assets/jar-light

magick assets/jar/liquid_blood_col.orig.png \( +clone -crop 18x75+0+150 +repage -resize '18x122!' \) \
    -geometry +0+150 -compose over -composite "$dark/liquid_blood_col.png"

for f in liquid_blood_base liquid_blood_col bubble liquid_blood_meniscus; do
    magick "$dark/$f.png" -channel RGB -level 0%,100%,1.3 +channel "$light/$f.png"
done
for f in liquid_trash_base liquid_trash_col liquid_trash_meniscus; do
    magick "$dark/$f.png" -channel RGB -level 0%,100%,1.24 +channel "$light/$f.png"
done

