# Creature art

Original creatures for Ninth (ADR-0012). Minimalist pixel art (ADR-0011): ~48×48 native sprites,
shared palette, 1 px dark outline, very readable at small sizes.

## Pipeline

1. Render with ForgeGUI (style **Ninth creatures — minimalist pixel**, type `pixel_item`), or with
   Gemini using the one-shot sheet prompt below.
2. Put raw renders in `Assets-src/creatures/raw/<id>.png` (or the whole sheet as `raw/sheet.png`).
3. Pixelize to native size, transparent background, snapped to the shared palette:
   ```
   python3 Assets-src/tools/pixelize.py raw/wickling.png out/creature_wickling.png --palette ninth
   ```
4. Add to `Ninth/Resources/Assets.xcassets/creature_<id>.imageset/`. The app draws sprites with
   nearest-neighbour scaling; until a sprite exists, it shows a coloured pixel placeholder.

## Style rules (shared by every prompt)

Minimalist 2D pixel art for an original creature-collector game. ~48×48 pixel grid, crisp square
pixels, no anti-aliasing, no gradients, no dithering. 1-pixel dark plum outline `#231a2e`.
Flat colours with at most 2–3 shading steps, light from top-left. Soft warm palette (cream
`#fff4e0`, pink `#f6b3c4`, rose `#e8718f`, butter `#ffd97d`, gold `#f4c24f`, orange `#f6a05a`,
tan `#e0aa6e`, brown `#9a6440`, mint `#a6e6c8`, green `#74c77f`, sky `#9fd2f5`, blue `#5f95e0`,
navy `#3c4b91`, lavender `#cfc6e2`, purple `#9b7fd6`, grape `#6d55b0`, stone `#9c97a8`,
ink `#3a2e4a`). Big readable silhouette, big eyes with one white highlight pixel. Full body,
three-quarter view, plain white background, no shadow, no text. Must not resemble any existing
Pokémon or other franchise character.

## The creatures

| id | Name | Line / stage | Description |
|---|---|---|---|
| wickling | Wickling | Mind 1 | Tiny round fuzzy moth chick, cream + lavender puffball body, two stubby wings, big curious eyes, one short antenna shaped like a candle wick with a small gold flame. |
| lumoth | Lumoth | Mind 2 | Small moth, lavender wings with glowing butter-yellow spots, fluffy cream collar, wick antenna now two thin antennae with tiny flames. |
| inklume | Inklume | Mind 3 | Slender upright moth, purple wings streaked with dark ink lines like handwriting, a quill-shaped tail, calm clever eyes. |
| archivoth | Archivoth | Mind 4 | Large majestic lantern moth, wings patterned like open book pages, glowing gold lantern abdomen, grape and navy tones, wise expression. |
| pebblit | Pebblit | Body 1 | Baby armadillo curled half into a ball, pebble-textured stone-grey shell, mint belly, tiny legs, sleepy happy eyes. |
| dashdillo | Dashdillo | Body 2 | Small energetic armadillo mid-dash, segmented shell with green stripes, sweatband on its head, determined grin. |
| strydillo | Strydillo | Body 3 | Upright running armadillo, long legs, shell stripes like running-track lanes in green and cream, athletic and confident. |
| bouldash | Bouldash | Body 4 | Big boulder-armoured armadillo, heavy stone plates with moss-green accents, strong legs in a sprint stance, unstoppable look. |
| fuzzlet | Fuzzlet | Spark 1 | Tiny pink axolotl, frilly rose gills with little static sparks, round body, cheeky surprised smile. |
| riffolotl | Riffolotl | Spark 2 | Small axolotl with a tail shaped like a guitar pick, pink and orange, gills like short guitar strings, playful pose. |
| ampolotl | Ampolotl | Spark 3 | Bigger axolotl, gills like coiled cables ending in little jack plugs, eyes like glowing VU meters, rose and gold, loud attitude. |
| hazelotl | Hazelotl | Spark 4 | Large dreamy axolotl floating in a soft lavender haze, flowing gill fronds like reverb trails, half-closed eyes looking down, shoegaze vibe. |

## One-shot Gemini prompt (all 12 in one sheet)

Use this if ForgeGUI is out of credits. Paste it into Gemini as-is, then send the image back.

```text
Create ONE image: a clean sprite sheet of 12 ORIGINAL cute monster creatures for a creature-collector game, laid out in a strict grid of 3 rows × 4 columns on a plain pure-white background, every creature centred in its own equal square cell with generous white space between cells, no grid lines, no text, no labels, no numbers, no shadows.

ART STYLE (same for all 12): minimalist 2D pixel art, each creature drawn on its own ~48×48 pixel grid then scaled up so every pixel is a crisp, perfectly square, equal-sized block. No anti-aliasing, no blur, no gradients, no dithering noise, no painterly texture. A clean 1-pixel dark plum outline (#231a2e) around every silhouette. Flat colours with at most 2–3 shading steps, light from the top-left. Soft warm limited palette only: cream #fff4e0, pink #f6b3c4, rose #e8718f, butter #ffd97d, gold #f4c24f, orange #f6a05a, tan #e0aa6e, brown #9a6440, mint #a6e6c8, green #74c77f, sky #9fd2f5, blue #5f95e0, navy #3c4b91, lavender #cfc6e2, purple #9b7fd6, grape #6d55b0, stone #9c97a8, ink #3a2e4a. Big, simple, readable silhouettes; large expressive eyes with one white highlight pixel. Full body, three-quarter front view. They must NOT resemble any existing Pokémon, Digimon or other franchise character.

Each ROW is one evolution line, growing bigger and more detailed from left (baby) to right (final form):

ROW 1 — study moth line (purples, lavender, gold):
1. tiny round fuzzy moth chick, cream and lavender puffball, two stubby wings, big curious eyes, one short antenna shaped like a candle wick with a small gold flame on top;
2. small moth with lavender wings dotted with glowing butter-yellow spots, fluffy cream collar, two thin antennae with tiny flames;
3. slender upright moth, purple wings streaked with dark ink lines like handwriting, quill-shaped tail, calm clever eyes;
4. large majestic lantern moth, wings patterned like open book pages, glowing gold lantern belly, grape and navy tones, wise expression.

ROW 2 — runner armadillo line (stone grey, greens, cream):
1. baby armadillo half curled into a ball, pebble-textured stone-grey shell, mint belly, tiny legs, sleepy happy eyes;
2. small energetic armadillo mid-dash, segmented shell with green stripes, sweatband on its head, determined grin;
3. upright running armadillo with long legs, shell stripes like running-track lanes in green and cream, confident athletic pose;
4. big boulder-armoured armadillo, heavy stone plates with moss-green accents, strong legs in a sprinting stance, unstoppable look.

ROW 3 — music axolotl line (pinks, rose, orange, gold, lavender):
1. tiny pink axolotl, frilly rose gills crackling with little static sparks, round body, cheeky surprised smile;
2. small axolotl whose tail is shaped like a guitar pick, pink and orange, gills like short guitar strings, playful pose;
3. bigger axolotl with gills like coiled audio cables ending in little jack plugs, eyes like glowing VU meters, rose and gold, loud attitude;
4. large dreamy axolotl floating in a soft lavender haze, long flowing gill fronds like reverb trails, half-closed eyes looking down at its feet, shoegaze vibe.

Keep all 12 in the same consistent pixel size, outline weight and palette, like one official sprite sheet.
```

## Generated so far

| id | Tool | Status |
|---|---|---|
| wickling | ForgeGUI (`ninth-wickling-v1`) | rendered; not imported yet (image host not reachable from Claude's sandbox) |
| others | — | waiting |
