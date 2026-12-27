#!/bin/sh
# The light look's liquids: the dark set's with their shadows lifted (gamma 1.3 for the
# blood, 1.24 for the ash), since a bright room lights what sits in it. The bright
# studio's own liquid renders went grey at the base. Run from the repository root after
# rendering the dark set.
set -eu
dark=app/assets/jar
light=app/assets/jar-light

for f in liquid_blood_base liquid_blood_col bubble liquid_blood_meniscus; do
    magick "$dark/$f.png" -channel RGB -level 0%,100%,1.3 +channel "$light/$f.png"
done
for f in liquid_trash_base liquid_trash_col liquid_trash_meniscus; do
    magick "$dark/$f.png" -channel RGB -level 0%,100%,1.24 +channel "$light/$f.png"
done

