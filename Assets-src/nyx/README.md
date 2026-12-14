# Nyx pixel art

- `nyx.py` — reference generator for Nyx's 26×30 sprite (hair styles, outfits, accessories). The app
  draws her at runtime from the same grid in `Shared/HeroSprite.swift`; keep the two in sync.
- `icon.py` — renders the app icon (light + dark) from the sprite. Run `python3 icon.py`, copy
  `AppIcon*.png` into `Ninth/Resources/Assets.xcassets/AppIcon.appiconset/`.
- `preview.png` — the six default variants.
