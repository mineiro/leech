# Leech icons

`Leech.icon` contains Latch in light and dark. `app/app.sh` compiles it with Xcode’s `actool` before signing. `leech-mascot.icns` is the full Retina fallback on macOS 15.

`dock/` holds the Display P3 tiles at 512 px, twice what the Dock ever draws, and their 128, 64, 32 and 16 px versions. `portraits/` holds the same choices as 256 px sRGB images for the window on both platforms. Names are `<character>-<finish>-<state>.png`, e.g. `stopper-blood-resting.png`. `blood` is Cherry, `rose` is a separate finish. The older standalone PNGs, `alternates/`, `linux/` and animation studies are outside the app build.

On Linux, `app/linux.sh` installs `hicolor/` with all 20 awake choices at seven sizes. Light keeps the original IDs. Other finishes add `-dark`, `-blood` or `-rose`. `X-Leech-Finish` records the preference separately so Automatic can switch the resolved ID. Keep the order of the choices in `app/icons.blood` and `app/native/mac.m` in sync.

To refresh the README strip and GitHub card from the repository root:

```sh
magick montage assets/icons/portraits/{latch,stopper,bulb,gauge,classic}-light-awake.png -background none -tile 5x1 -geometry 148x148+0+0 docs/icons.png
sh design/social/render.sh
```

The card uses Chrome on macOS with Apple Garamond Bold Italic, SF Pro Rounded and Maple Mono installed locally. The HTML has fallback fonts. Upload `design/social/preview.png` in the GitHub repository's **Settings → General → Social preview** to change the live card.
