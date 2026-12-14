// Deadline countdown — copy to <Vault>/Ninth/Addons/deadline-countdown/
function daysLeft(due) {
  if (!due) return "";
  var d = new Date(due.slice(0, 10) + "T00:00:00");
  var now = new Date(ninth.now().slice(0, 10) + "T00:00:00");
  var n = Math.round((d - now) / 86400000);
  return n < 0 ? "overdue" : (n === 0 ? "today" : n + "d");
}

function render() {
  var items = ninth.notes.query({ type: "deadline", limit: 30 })
    .filter(function (n) { return n.status !== "done" && n.due; })
    .sort(function (a, b) { return a.due < b.due ? -1 : 1; })
    .slice(0, 5)
    .map(function (n) { return daysLeft(n.due) + " · " + n.title; });
  ninth.ui.card({
    title: "⏳ Next deadlines",
    items: items.length ? items : ["Nothing due. Go touch grass."]
  });
}
