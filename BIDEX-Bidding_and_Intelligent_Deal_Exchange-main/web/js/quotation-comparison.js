const requirementId = new URLSearchParams(location.search).get("requirement");
const cards = document.getElementById("quotes");
let rows = [];
let requirement;
let order;

async function load() {
    requirement = await api("/requirements/" + requirementId);
    document.getElementById("reqDetails").textContent =
        requirement.product_name + " · " + requirement.quantity + " " + requirement.unit +
        " · " + requirement.location + " · " + requirement.status;
    rows = [];
    if (requirement.quotation_count) {
        const result = await api("/requirements/" + requirementId + "/quotations/compare");
        rows = result.quotations;
    }
    const orders = await api("/orders");
    order = orders.find(item => item.requirement_id === requirement.id);
    render();
}

function render() {
    const search = document.getElementById("search").value.toLowerCase().trim();
    const sort = document.getElementById("sort").value;
    const sorted = rows.filter(q => (q.distributor + " " + q.brand).toLowerCase().includes(search));
    if (sort === "price") sorted.sort((a, b) => Number(a.total_price) - Number(b.total_price));
    if (sort === "delivery") sorted.sort((a, b) => a.delivery_days - b.delivery_days);
    if (sort === "warranty") sorted.sort((a, b) => b.warranty_years - a.warranty_years);
    cards.replaceChildren();
    if (!sorted.length) cards.append(element("p", rows.length ? "No matching quotations." : "No suppliers have quoted yet.", "empty"));
    for (const q of sorted) {
        const card = element("article", undefined, "quote");
        const body = element("div", undefined, "body");
        body.append(element("h3", q.distributor), element("p", q.brand + " " + q.model),
            element("p", money(q.total_price), "price"),
            element("p", money(q.unit_price) + " per unit · " + q.delivery_days + " days · " + q.warranty_years + " years warranty"),
            element("p", q.notes, "details"));
        if (q.recommended && requirement.status !== "Awarded") body.append(element("p", "Recommended", "badge"));
        if (requirement.status !== "Awarded") {
            const select = element("button", "Accept quotation", "btn");
            select.addEventListener("click", async () => {
                if (!confirm("Accept this quotation and close bidding?")) return;
                select.disabled = true;
                try {
                    await api("/quotations/" + q.id + "/accept", {method: "POST"});
                    await load();
                } catch (error) { reportError(error); select.disabled = false; }
            });
            body.append(select);
        } else if (q.status === "Accepted") {
            body.append(element("p", "Accepted", "badge"));
            if (order) body.append(element("p", "Order #" + order.id + " · " + order.status));
            else {
                const form = element("form");
                const label = element("label", "Delivery address ");
                const address = element("input");
                address.name = "delivery_address";
                address.required = true;
                label.append(address);
                const submit = element("button", "Create order", "btn");
                submit.type = "submit";
                form.append(label, submit);
                wireAction(form, async () => {
                    await api("/orders", {method: "POST", json: {quotation_id: q.id, delivery_address: address.value.trim()}});
                    await load();
                });
                body.append(form);
            }
        }
        card.append(body);
        cards.append(card);
    }
}
document.getElementById("search").addEventListener("input", render);
document.getElementById("sort").addEventListener("change", render);
requireAccount("CUSTOMER").then(user => {
    if (!user) return;
    if (!/^[1-9]\d*$/.test(requirementId || "")) return location.replace("customer-requirements.html");
    return load();
}).catch(reportError);
