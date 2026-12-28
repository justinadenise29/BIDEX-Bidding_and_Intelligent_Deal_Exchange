// Customer dashboard charts. Uses the helpers in charts.js.

async function renderCharts(requirements) {
    const largestFirst = map => [...map].sort((a, b) => b[1] - a[1]);
    const months = recentMonths();

    drawChart("chart-category", largestFirst(sumBy(requirements, r => r.category)),
        {empty: "Post a requirement to see this chart."});

    const byStatus = sumBy(requirements, r => r.status);
    drawChart("chart-status", ["Open", "Closed", "Awarded"].map(s => [s, byStatus.get(s) || 0]),
        {empty: "Post a requirement to see this chart."});

    const byMonth = sumBy(requirements, r => String(r.created_at).slice(0, 7));
    drawChart("chart-monthly", months.map(([key, label]) => [label, byMonth.get(key) || 0]),
        {type: "columns", empty: "No requirements posted in the last six months."});

    // Order value per category. Cancelled orders are not spend.
    const orders = (await api("/orders")).filter(o => o.status !== "Cancelled");
    const categoryOf = new Map(requirements.map(r => [r.id, r.category]));
    drawChart("chart-spend",
        largestFirst(sumBy(orders, o => categoryOf.get(o.requirement_id) || "Other", o => Number(o.total_payable))),
        {format: money, empty: "Place an order to see this chart."});
}
