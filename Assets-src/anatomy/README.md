# Anatomy figure

`Ninth/Resources/Data/anatomy.json` holds the front/back body outlines and muscle shapes (SVG path data) from
[react-native-body-highlighter](https://www.npmjs.com/package/react-native-body-highlighter) v3.2.0 by
ELABBASSI Hicham, **MIT licence** (see `LICENSE-react-native-body-highlighter`). Nyx draws them natively
(`Core/Train/SVGPath.swift`) in its own palette.

Regenerate: `npm pack react-native-body-highlighter`, then convert `dist/assets/bodyFront.js` / `bodyBack.js`
to `{front:[{slug,paths}], back:[…], frontBox:[0,0,724,1448], backBox:[724,0,724,1448]}`.
