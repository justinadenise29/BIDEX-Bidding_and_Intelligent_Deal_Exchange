async function renderOrders(role) {
    const orders = await api("/orders");
    const list = document.getElementById("orders-list");
    list.replaceChildren();
    if (!orders.length) list.append(element("p", "No orders yet.", "empty-state"));
    for (const order of orders) {
        const card = element("article", undefined, "requirement-card");
        card.append(element("h3", "Order #" + order.id + " · " + order.product),
            element("p", order.quantity + " units · " + money(order.total_payable) + " including the platform fee"),
            element("p", order.status + " · Expected delivery " + order.expected_delivery),
            element("p", "Deliver to " + order.delivery_address));
        const statuses = role === "DISTRIBUTOR"
            ? {Pending: ["In Progress", "Cancelled"], "In Progress": ["Delivered", "Cancelled"]}
            : {Pending: ["Cancelled"]};
        for (const status of statuses[order.status] || []) {
            const button = element("button", "Mark " + status, "button button-light");
            button.addEventListener("click", async () => {
                if (!confirm("Change this order to " + status + "?")) return;
                button.disabled = true;
                try {
                    await api("/orders/" + order.id + "/status", {method: "PATCH", json: {status}});
                    await renderOrders(role);
                } catch (error) { reportError(error); button.disabled = false; }
            });
            card.append(button);
        }
        if (order.stars) card.append(element("p", "Your rating: " + order.stars + " / 5"));
        else if (role === "CUSTOMER" && order.status === "Delivered") {
            const select = element("select");
            select.setAttribute("aria-label", "Stars for this supplier");
            for (const n of [5, 4, 3, 2, 1]) select.append(element("option", String(n)));
            const rate = element("button", "Rate supplier", "button button-light");
            rate.addEventListener("click", async () => {
                rate.disabled = true;
                try {
                    await api("/orders/" + order.id + "/review", {method: "POST", json: {stars: Number(select.value)}});
                    await renderOrders(role);
                } catch (error) { reportError(error); rate.disabled = false; }
            });
            card.append(select, rate);
        }
        list.append(card);
    }
}
