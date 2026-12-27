#!/bin/sh
# The light look's liquids: the dark set's, with their shadows lifted (gamma 1.3 for the
# blood, 1.24 for the ash), since a bright room lights what sits in it. The bright-studio
# renders of the liquids came out grey at the base, so they're graded rather than rendered.
# Run from the repository root.
set -eu
src=app/assets/jar
dst=app/assets/jar-light
for f in liquid_blood_base liquid_blood_col bubble liquid_blood_meniscus; do
    magick "$src/$f.png" -channel RGB -level 0%,100%,1.3 +channel "$dst/$f.png"
done
for f in liquid_trash_base liquid_trash_col liquid_trash_meniscus; do
    magick "$src/$f.png" -channel RGB -level 0%,100%,1.24 +channel "$dst/$f.png"
done
