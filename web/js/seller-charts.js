// Supplier dashboard charts. Uses the helpers in charts.js.

// all: every requirement, mine: this supplier's quotations, available: open requirements not yet quoted.
async function renderSupplierCharts(all, mine, available) {
    const largestFirst = map => [...map].sort((a, b) => b[1] - a[1]);

    const byStatus = sumBy(mine, q => q.status);
    drawChart("chart-status", ["Pending", "Accepted", "Rejected"].map(s => [s, byStatus.get(s) || 0]),
        {empty: "Submit a quotation to see this chart."});

    drawChart("chart-category", largestFirst(sumBy(available, r => r.category)),
        {empty: "No open requirements to quote on."});

    const byMonth = sumBy(mine, q => String(q.created_at).slice(0, 7));
    drawChart("chart-monthly", recentMonths().map(([key, label]) => [label, byMonth.get(key) || 0]),
        {type: "columns", empty: "No quotations sent in the last six months."});

    // Order value per category. Cancelled orders are not sales.
    const orders = (await api("/orders")).filter(o => o.status !== "Cancelled");
    const categoryOf = new Map(all.map(r => [r.id, r.category]));
    drawChart("chart-sales",
        largestFirst(sumBy(orders, o => categoryOf.get(o.requirement_id) || "Other", o => Number(o.total_payable))),
        {format: money, empty: "Win an order to see this chart."});
}
