// JavaScript extracted from customer-dashboard.html.

let requirements = [];


const form = document.getElementById("requirement-form");
const list = document.getElementById("requirements-list");
const searchInput = document.getElementById("search-input");
const categoryFilter = document.getElementById("filter-category");

const dayMs = 86400000;
function localMidnightUTC() {
    const now = new Date();
    return Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
}
function setDeadlineRange() {
    const day = localMidnightUTC();
    const deadline = document.getElementById("deadline");
    deadline.min = new Date(day + dayMs).toISOString().slice(0, 10);
    deadline.max = new Date(day + 365 * dayMs).toISOString().slice(0, 10);
}
setDeadlineRange();

function formatCurrency(value) {
    return "₹" + Number(value).toLocaleString("en-IN");
}

function formatDate(value) {
    return new Date(value + "T00:00:00").toLocaleDateString("en-IN", {
        day: "numeric",
        month: "short",
        year: "numeric"
    });
}

function updateStats() {
    document.getElementById("stat-total").textContent =
        requirements.length;

    document.getElementById("stat-open").textContent =
        requirements.filter(item => item.status === "Open").length;

    document.getElementById("stat-categories").textContent =
        new Set(requirements.map(item => item.category)).size;
}

function renderRequirements() {
    list.replaceChildren();

    const search = searchInput.value.trim().toLowerCase();
    const category = categoryFilter.value;

    const filtered = requirements.filter(item => {
        const text = [
            item.name,
            item.category,
            item.location,
            item.specifications
        ].join(" ").toLowerCase();

        return text.includes(search) &&
            (category === "all" || item.category === category);
    });

    if (filtered.length === 0) {
        const empty = document.createElement("div");
        empty.className = "empty-state";

        empty.textContent = requirements.length === 0
            ? "No requirements created yet. Create your first requirement above."
            : "No matching requirements found. Try a different search or category.";

        list.appendChild(empty);
    }

    filtered.forEach(item => {
        const card = document.createElement("article");
        card.className = "requirement-card";

        const top = document.createElement("div");
        top.className = "requirement-top";

        const heading = document.createElement("div");

        const title = document.createElement("h3");
        title.textContent = item.name;

        const tag = document.createElement("span");
        tag.className = "category-tag";
        tag.textContent = item.category;

        heading.append(title, tag);

        const budget = document.createElement("div");
        budget.className = "budget";
        budget.textContent = item.budget
            ? formatCurrency(item.budget)
            : "Budget not specified";

        top.append(heading, budget);

        const details = document.createElement("div");
        details.className = "details";

        const detailItems = [
            ["Quantity", item.quantity + " units"],
            ["Delivery Location", item.location],
            ["Quote by", formatDate(item.deadline)],
            ["Status", item.status]
        ];

        detailItems.forEach(([labelText, valueText]) => {
            const wrapper = document.createElement("div");

            const label = document.createElement("div");
            label.className = "detail-label";
            label.textContent = labelText;

            const value = document.createElement("div");
            value.className = "detail-value";
            value.textContent = valueText;

            wrapper.append(label, value);
            details.appendChild(wrapper);
        });

        const specs = document.createElement("p");
        specs.className = "specs";
        specs.textContent = item.specifications;

        const actions = document.createElement("div");
        actions.className = "requirement-actions";

        const compare = element("a", "Compare quotations", "button button-primary");
        compare.href = "quotation-comparison.html?requirement=" + item.id;
        actions.append(compare);
        if (item.status === "Open") {
            const close = element("button", "Close bidding", "button button-light");
            close.addEventListener("click", async () => {
                if (!confirm("Close bidding on this requirement?")) return;
                close.disabled = true;
                try {
                    await api("/requirements/" + item.id + "/close", {method: "POST"});
                    await loadRequirements();
                } catch (error) { reportError(error); close.disabled = false; }
            });
            actions.append(close);
        }
        card.append(top, details, specs, actions);
        list.appendChild(card);
    });

    updateStats();
}

async function loadRequirements() {
    const data = await api("/requirements?mine_only=true");
    requirements = data.map(r => ({...r, name: r.product_name, specifications: r.description}));
    renderRequirements();
}

wireAction(form, async () => {
    const value = id => document.getElementById(id).value.trim();
    const deadlineDays = (Date.parse(value("deadline")) - localMidnightUTC()) / dayMs;
    await api("/requirements", {method: "POST", json: {
        product_name: value("product-name"), category: value("category"),
        quantity: Number(value("quantity")), budget: value("budget") || null,
        location: value("location"), deadline_days: deadlineDays, description: value("specifications")
    }});
    form.reset();
    setDeadlineRange();
    await loadRequirements();
    document.getElementById("requirements-section").scrollIntoView();
});

searchInput.addEventListener("input", renderRequirements);
categoryFilter.addEventListener("change", renderRequirements);

document.querySelectorAll(".nav-item").forEach(button => {
    button.addEventListener("click", () => {
        document.querySelectorAll(".nav-item").forEach(item => {
            item.classList.remove("active");
        });

        button.classList.add("active");

        document.getElementById(button.dataset.target).scrollIntoView({
            behavior: "smooth"
        });
    });
});

requireAccount("CUSTOMER").then(async user => {
    if (user) await Promise.all([loadRequirements(), renderOrders("CUSTOMER")]);
}).catch(reportError);
