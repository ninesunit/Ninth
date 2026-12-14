// Water tracker — a tiny Ninth add-on. Copy this folder to <Vault>/Ninth/Addons/water-tracker/
var GOAL = 8;

function today() { return ninth.now().slice(0, 10); }

function glasses() {
  if (ninth.storage.get("day") !== today()) {
    ninth.storage.set("day", today());
    ninth.storage.set("count", "0");
  }
  return parseInt(ninth.storage.get("count") || "0", 10);
}

function render() {
  var n = glasses();
  ninth.ui.card({
    title: "💧 Water",
    subtitle: n + " / " + GOAL + " glasses today",
    progress: Math.min(1, n / GOAL),
    text: n >= GOAL ? "Fully hydrated. Your creature is impressed." : "Sip sip.",
    buttons: [{ id: "add", label: "+1 glass" }, { id: "undo", label: "Undo" }]
  });
}

function onAction(id) {
  var n = glasses();
  if (id === "add") {
    n += 1;
    if (n % 4 === 0) { ninth.creature.xp(1); }
  } else if (id === "undo" && n > 0) {
    n -= 1;
  }
  ninth.storage.set("count", String(n));
  render();
}
