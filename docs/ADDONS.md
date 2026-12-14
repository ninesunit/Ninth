# Add-on API

Add-ons are small JavaScript programs that extend Ninth without reinstalling the app
(CLAUDE.md §9.2). They run inside JavaScriptCore with a **permission-checked** `ninth` API.

## Install

1. Copy an add-on folder into your vault: `Ninth/Addons/<folder>/` (needs `manifest.json` + `main.js`).
2. Ninth › More › **Rules & add-ons** → pull to refresh.
3. Read the permissions and tap **Allow and run**. If the code or manifest changes later,
   Ninth asks again.

Ready-made add-ons live in the repo's `addons-library/`.

## manifest.json

```json
{
  "name": "Water tracker",
  "version": "1.0.0",
  "description": "What it does, shown before approval.",
  "permissions": ["storage", "creature"],
  "entry": "main.js"
}
```

| Permission | Grants |
|---|---|
| `notes` | `ninth.notes.query(...)` — titles, types, statuses, due dates of your notes |
| `notify` | `ninth.notify(title, body)` |
| `storage` | `ninth.storage.get/set` — up to 100 small string values, private to the add-on |
| `creature` | `ninth.creature.xp(n)` — at most 20 Bond XP per day across all add-ons |

There is **no network, no file access, no `fetch`/`XMLHttpRequest`/`WebSocket`**. Each call
has a 2-second limit; slower add-ons are reported and ignored.

## Entry points

```js
function render() { ninth.ui.card({...}) }   // called when the card is shown
function onAction(id) { ... }                // a card button was tapped
```

## API

```js
ninth.ui.card({
  title: "💧 Water",           // required
  subtitle: "3 / 8 glasses",
  text: "Some text",
  progress: 0.375,               // 0...1, draws a pixel progress bar
  items: ["line 1", "line 2"],   // up to 20
  buttons: [{ id: "add", label: "+1 glass" }]   // up to 4
});

ninth.notes.query({ type: "deadline", search: "DSA", limit: 20 })
// → [{ title, path, type, status, due: "2026-12-18T17:00" }]

ninth.notify("Title", "Body");
ninth.storage.get("key");            // string or null
ninth.storage.set("key", "value");
ninth.creature.xp(1);
ninth.now();                         // "2026-12-14T09:30" (Malaysia time)
ninth.log("debug message");          // shows in Settings › Debug › Logs
```

The on-device AI is deliberately **not** allowed to write add-ons (CLAUDE.md §9). Ask Claude
for one instead: "make me an add-on that …".
