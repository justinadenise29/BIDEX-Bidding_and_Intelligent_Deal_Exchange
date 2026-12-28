// Dashboard charts, drawn with plain HTML and CSS (no chart library).

function sumBy(items, key, amount = () => 1) {
    const totals = new Map();
    for (const item of items) totals.set(key(item), (totals.get(key(item)) || 0) + amount(item));
    return totals;
}

// The last six calendar months, oldest first, as ["2026-07", "Jul 26"].
function recentMonths() {
    const now = new Date();
    return [5, 4, 3, 2, 1, 0].map(back => {
        const d = new Date(now.getFullYear(), now.getMonth() - back, 1);
        const key = d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0");
        return [key, d.toLocaleDateString("en-IN", {month: "short"}) + " " + key.slice(2, 4)];
    });
}

// rows is a list of [label, value]. type is "bars" (horizontal) or "columns".
function drawChart(id, rows, {type = "bars", format = String, empty = "No data yet."} = {}) {
    const box = document.getElementById(id);
    box.replaceChildren();
    const max = Math.max(0, ...rows.map(row => row[1]));
    if (max === 0) {
        box.append(element("p", empty, "chart-empty"));
        return;
    }
    const chart = element("ul", undefined, "chart-" + type);
    for (const [label, value] of rows) {
        const row = element("li");
        row.title = label + ": " + format(value);
        const track = element("span", undefined, "chart-track");
        const bar = element("span", undefined, "chart-bar");
        bar.style.setProperty("--size", (value / max * 100) + "%");
        track.append(bar);
        row.append(element("span", label, "chart-label"), track, element("span", format(value), "chart-value"));
        chart.append(row);
    }
    box.append(chart);
}
