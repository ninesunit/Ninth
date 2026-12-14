# Creature art

Original creatures for Ninth (ADR-0012). Pixel art that reads instantly (ADR-0011), and
**cool**: sleek, powerful, battle-ready designs in the spirit of the best modern monster-game
starters. Babies are compact and confident; final forms are tall, heroic and a bit intimidating.

> Prompts never name existing characters ("like Greninja / Charizard / Ceruledge"): image tools
> then copy them, and Ninth's creatures must be original (CLAUDE.md §2). Instead the prompts
> describe *why* those designs are cool — sharp silhouettes, strong poses, elemental effects,
> armour, scarves and flame trails.

## Pipeline

1. Render with ForgeGUI (style **Ninth creatures — minimalist pixel**, v2, type `pixel_item`), or
   with Gemini using the one-shot sheet prompt below.
2. Put raw renders in `Assets-src/creatures/raw/<id>.png`, or a whole sheet as `raw/sheet.png` and
   cut it with `python3 Assets-src/tools/slice_sheet.py raw/sheet.png raw/`.
3. Pixelize to native size, transparent background, snapped to the shared palette:
   ```
   python3 Assets-src/tools/pixelize.py raw/wickling.png out/creature_wickling.png --palette ninth
   ```
4. Add to `Ninth/Resources/Assets.xcassets/creature_<id>.imageset/`. The app scales sprites with
   nearest-neighbour; until a sprite exists it shows a coloured pixel placeholder.

## Style rules (shared by every prompt)

Clean 2D pixel art, ~64×64 grid, crisp square pixels, no anti-aliasing / gradients / dithering.
1-pixel outline `#231a2e`. Flat colour, 3 shading steps, strong rim light from top-left, small
glowing elemental accents (flames, runes, sparks). Sharp, angular, dynamic silhouettes; narrow
intense eyes with one bright highlight pixel; confident three-quarter battle stances.
Palette: black `#231a2e`, ink `#3a2e4a`, navy `#3c4b91`, blue `#5f95e0`, sky `#9fd2f5`,
grape `#6d55b0`, purple `#9b7fd6`, lavender `#cfc6e2`, wine `#a83a55`, rose `#e8718f`,
pink `#f6b3c4`, fire red `#e8453c`, ember `#ff7a3a`, flame gold `#ffc24a`, pale flame `#fff1a8`,
cream `#fff4e0`, stone `#9c97a8`, dark stone `#7d7695`, moss `#3f8a5c`, green `#74c77f`,
brown `#9a6440`. Plain white background, no shadow, no text. Original designs only.

## The creatures

| id | Name | Line / stage | Description |
|---|---|---|---|
| wickling | Wickling | Mind 1 · arcane ninja moth | Compact navy-and-lavender moth chick with sharp determined eyes, a short tattered scarf, stubby swept-back wings, and a candle-wick antenna burning with a small gold flame. |
| lumoth | Lumoth | Mind 2 | Lean, agile moth in a low crouch, wings swept back like a ninja's scarf, glowing gold runes on the wings, two flame-tipped antennae, narrow focused eyes. |
| inklume | Inklume | Mind 3 | Tall slender ninja-moth, ink-black and grape wings ending in brush-tip blades, a long flowing ink scarf, glowing gold eyes, holding sharp quill darts between its fingers. |
| archivoth | Archivoth | Mind 4 | Commanding arcane moth warrior, huge wings like torn spellbook pages covered in glowing gold runes, a lantern core burning in its chest, long ink scarf whipping behind, a staff of gold light; elegant and deadly. |
| pebblit | Pebblit | Body 1 · magma titan armadillo | Chunky little armadillo standing tough, stone-grey shell with glowing orange magma cracks, a tiny nose horn, fierce little grin, clenched paws. |
| dashdillo | Dashdillo | Body 2 | Athletic armadillo on two legs mid-sprint, shell plates split by bright magma seams, two short horns, taped fists, a trail of embers behind its feet. |
| strydillo | Strydillo | Body 3 | Muscular bipedal armadillo brawler, rocky armour plates with molten orange between them, curved horns, a long armoured tail, fierce burning eyes, fighting stance. |
| bouldash | Bouldash | Body 4 | Towering dragon-like armadillo titan, massive boulder shoulder plates, a molten core glowing through cracks in its chest, big curved horns, a spiked tail club trailing fire, heroic battle roar. |
| fuzzlet | Fuzzlet | Spark 1 · spectral sound knight axolotl | Small rose axolotl with violet spark-crackling gills, a mischievous sharp grin, a little ember burning at the tail tip, standing ready. |
| riffolotl | Riffolotl | Spark 2 | Lean upright axolotl, tail shaped like a sharp guitar-pick blade, gills like crackling strings of violet flame, cocky pose, one fist raised. |
| ampolotl | Ampolotl | Spark 3 | Armoured axolotl warrior with a crest-like helmet head, gills turned into coiled cable whips with glowing jack-plug tips, VU-meter eyes, wreathed in purple fire. |
| hazelotl | Hazelotl | Spark 4 | Spectral axolotl knight in wine-and-rose armour, long violet-flame gills streaming behind like a cape, wielding twin sabers of glowing sound waves, floating in a soft haze; cold, cool and powerful. |

## One-shot Gemini prompt (all 12 in one sheet)

Paste into Gemini as-is, then send the image back to Claude.

```text
Create ONE image: a premium sprite sheet of 12 ORIGINAL monster creatures for a creature-collector game, laid out in a strict grid of 3 rows × 4 columns on a plain pure-white background. Each creature is centred in its own equal square cell with generous white space between cells. No grid lines, no text, no labels, no numbers, no shadows.

ART STYLE (identical for all 12): clean 2D pixel art. Each creature is drawn on its own ~64×64 pixel grid, then scaled up so every pixel is a crisp, perfectly square, equal-sized block. No anti-aliasing, no blur, no gradients, no dithering noise, no painterly texture. A clean 1-pixel dark plum outline (#231a2e) around every silhouette. Flat colours with 3 shading steps, a strong rim light from the top-left, and small glowing elemental accents (flames, runes, sparks).

DESIGN: these must look COOL — sleek, powerful and battle-ready, like the best modern monster-game starters and their final evolutions. Sharp, angular, dynamic silhouettes; swept-back shapes; flowing scarves, flame trails and armour plates; narrow, intense eyes with one bright highlight pixel; confident three-quarter battle stances. Babies (left column) are compact and confident, not chubby or derpy. Final forms (right column) are tall, heroic and a little intimidating. Every design must be completely ORIGINAL and must NOT resemble any existing Pokémon, Digimon or other franchise character.

PALETTE (use only these): black #231a2e, ink #3a2e4a, navy #3c4b91, blue #5f95e0, sky #9fd2f5, grape #6d55b0, purple #9b7fd6, lavender #cfc6e2, wine #a83a55, rose #e8718f, pink #f6b3c4, fire red #e8453c, ember #ff7a3a, flame gold #ffc24a, pale flame #fff1a8, cream #fff4e0, stone #9c97a8, dark stone #7d7695, moss #3f8a5c, green #74c77f, brown #9a6440.

Each ROW is one evolution line, growing bigger, sharper and more powerful from left (stage 1) to right (stage 4):

ROW 1 — ARCANE NINJA MOTH line (navy, grape, purple, lavender, gold flames):
1. compact navy-and-lavender moth chick with sharp determined eyes, a short tattered scarf, stubby swept-back wings, and a candle-wick antenna burning with a small gold flame;
2. lean, agile moth in a low crouch, wings swept back like a ninja's scarf, glowing gold runes on its wings, two flame-tipped antennae, narrow focused eyes;
3. tall slender ninja-moth, ink-black and grape wings ending in brush-tip blades, a long flowing ink scarf, glowing gold eyes, sharp quill darts held between its fingers;
4. commanding arcane moth warrior, huge wings like torn spellbook pages covered in glowing gold runes, a lantern core burning in its chest, a long ink scarf whipping behind it, holding a staff of gold light — elegant and deadly.

ROW 2 — MAGMA TITAN ARMADILLO line (stone greys, moss, glowing ember and gold magma):
1. chunky little armadillo standing tough, stone-grey shell with glowing orange magma cracks, a tiny nose horn, a fierce little grin, clenched paws;
2. athletic armadillo on two legs mid-sprint, shell plates split by bright magma seams, two short horns, taped fists, a trail of embers behind its feet;
3. muscular bipedal armadillo brawler, rocky armour plates with molten orange glowing between them, curved horns, a long armoured tail, fierce burning eyes, fighting stance;
4. towering dragon-like armadillo titan, massive boulder shoulder plates, a molten core glowing through cracks in its chest, big curved horns, a spiked tail club trailing fire, heroic battle roar.

ROW 3 — SPECTRAL SOUND-KNIGHT AXOLOTL line (rose, wine, pink, violet flame, gold):
1. small rose axolotl with violet spark-crackling gills, a mischievous sharp grin, a little ember burning at the tip of its tail, standing ready;
2. lean upright axolotl whose tail is a sharp guitar-pick-shaped blade, gills like crackling strings of violet flame, cocky pose with one fist raised;
3. armoured axolotl warrior with a crest-like helmet head, gills turned into coiled cable whips with glowing jack-plug tips, eyes like glowing VU meters, wreathed in purple fire;
4. spectral axolotl knight in wine-and-rose armour, long violet-flame gills streaming behind it like a cape, wielding twin sabers made of glowing sound waves, floating in a soft haze — cold, cool and powerful.

Keep all 12 consistent in pixel size, outline weight, lighting and palette, like one official sprite sheet.
```

## Generated so far

| What | Source | Status |
|---|---|---|
| All 12 (sheet) | Gemini, one-shot prompt above (`raw/sheet.png`), 2026-12-14 | ✅ in the app |

Processing used for this sheet (the render is soft, not on a true pixel grid, so grid detection
doesn't work):

```
python3 Assets-src/tools/slice_sheet.py raw/sheet.png raw/
python3 Assets-src/tools/downscale_sprite.py raw/<id>.png out/creature_<id>.png \
    --factor 4 --outline --exclude "#a6e6c8,#74c77f,#3f8a5c,#5aaa63"
```

`--factor 4` is the same for every creature, so relative sizes stay right (babies ~45 px, finals
~64 px). Greens are left out of the palette because none of these creatures are green and they
caused stray specks. `preview/sheet_x5.png` shows all 12 at 5×.

The old ForgeGUI Wickling render (cute v1 style) was superseded and never imported.
