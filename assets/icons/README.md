# Leech icons

`leech-mascot.png` is Latch, the default. The Mac bundle uses its `.icns` version. `leech-rest.png` replaces it in the Dock while a successful cleanup result is open. The two pictures share the same outline and position.

`alternates/` holds the full-size Stopper, Bulb, Gauge and Classic tiles. Classic is the previous mascot. The older `leech.png` coil and animation studies are separate from the app's icon choices.

On Linux, `app/linux.sh` installs the seven `linux/leech-mascot-*.png` sizes and a 512px PNG per alternate. Keep the names in `app/icons.blood`, `app/native/mac.m` and `app/linux.sh` in sync.

To refresh the README strip and GitHub card from the repository root:

```sh
magick montage assets/icons/{leech-mascot,alternates/stopper,alternates/bulb,alternates/gauge,alternates/classic}.png -background none -tile 5x1 -geometry 148x148+0+0 docs/icons.png
sh design/social/render.sh
```

The card uses Chrome on macOS with Apple Garamond Bold Italic, SF Pro Rounded and Maple Mono installed locally. The HTML has fallback fonts. Upload `design/social/preview.png` in the GitHub repository's **Settings → General → Social preview** to change the live card.
