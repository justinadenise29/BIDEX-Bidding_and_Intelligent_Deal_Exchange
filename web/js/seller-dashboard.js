// JavaScript extracted from seller-dashboard.html.

const categories = [
    "Electronics",
    "Furniture",
    "Office Supplies",
    "Industrial Equipment",
    "Tools & Hardware",
    "Raw Materials",
    "Other"
];

let requirements = [];
let selectedCategories = [];
let matchingOnly = false;
let quotations = [];

function formatCurrency(value) {
    return "₹" + Number(value).toLocaleString("en-IN");
}

function formatDate(date) {
    return new Date(date + "T00:00:00").toLocaleDateString("en-IN", {
        day: "numeric",
        month: "short",
        year: "numeric"
    });
}

function renderCategories() {
    const container = document.getElementById("category-options");
    container.replaceChildren();

    categories.forEach(category => {
        const label = document.createElement("label");
        label.className = "category-option";

        const checkbox = document.createElement("input");
        checkbox.type = "checkbox";
        checkbox.value = category;
        checkbox.checked = selectedCategories.includes(category);

        checkbox.addEventListener("change", () => {
            selectedCategories = Array.from(
                container.querySelectorAll("input:checked")
            ).map(input => input.value);

            updateStats();
        });

        const text = document.createElement("span");
        text.textContent = category;

        label.append(checkbox, text);
        container.appendChild(label);
    });

    updateStats();
}

function renderRequirements() {
    const container = document.getElementById("requirements-list");
    container.replaceChildren();

    const search = document.getElementById("search-input").value
        .trim().toLowerCase();

    const filter = document.getElementById("category-filter").value;

    const filtered = requirements.filter(item => {
        const searchableText = [
            item.name,
            item.category,
            item.location,
            item.specs
        ].join(" ").toLowerCase();

        const matchesSearch = searchableText.includes(search);
        const matchesCategory = filter === "all" || item.category === filter;
        const matchesSupplier = !matchingOnly ||
            selectedCategories.includes(item.category);

        return matchesSearch && matchesCategory && matchesSupplier;
    });

    if (filtered.length === 0) {
        const empty = document.createElement("div");
        empty.className = "empty-state";
        empty.textContent =
            "No matching requirements found. Try another category or search term.";
        container.appendChild(empty);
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
        budget.textContent = item.budget ? formatCurrency(item.budget) : "Budget not specified";

        top.append(heading, budget);

        const details = document.createElement("div");
        details.className = "details";

        const detailItems = [
            ["Quantity", item.quantity + " units"],
            ["Delivery Location", item.location],
            ["Deadline", formatDate(item.deadline)],
            ["Requirement ID", "REQ-" + String(item.id).padStart(3, "0")]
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
        specs.textContent = item.specs;

        const button = document.createElement("button");
        button.className = "button button-primary";
        button.textContent = "Submit a Quote";

        button.addEventListener("click", () => {
            document.getElementById("quote-requirement").value = String(item.id);
            document.getElementById("quote-section").scrollIntoView({
                behavior: "smooth"
            });
        });

        card.append(top, details, specs, button);
        container.appendChild(card);
    });

    updateRequirementOptions();
    updateStats();
}

function updateRequirementOptions() {
    const select = document.getElementById("quote-requirement");
    const previousValue = select.value;

    select.replaceChildren();

    const placeholder = document.createElement("option");
    placeholder.value = "";
    placeholder.textContent = "Choose a requirement";
    select.appendChild(placeholder);

    requirements.forEach(item => {
        const option = document.createElement("option");
        option.value = String(item.id);
        option.textContent = item.name + " — " + item.category;
        select.appendChild(option);
    });

    if (requirements.some(item => String(item.id) === previousValue)) {
        select.value = previousValue;
    }
}

function updateStats() {
    const visibleRequirements = requirements.length;

    document.getElementById("stat-requirements").textContent =
        visibleRequirements;

    document.getElementById("stat-quotes").textContent = quotations.length;

    document.getElementById("stat-categories").textContent =
        selectedCategories.length;
}

function renderQuotations() {
    const container = document.getElementById("quotation-list");
    container.replaceChildren();

    if (quotations.length === 0) {
        const empty = document.createElement("div");
        empty.className = "empty-state";

        const strong = document.createElement("strong");
        strong.textContent = "No quotations submitted yet.";

        empty.append(
            strong,
            document.createElement("br"),
            document.createTextNode(
                "Select a customer requirement and submit your first quotation above."
            )
        );

        container.appendChild(empty);
        updateStats();
        return;
    }

    quotations.forEach(quote => {
        const card = document.createElement("article");
        card.className = "quotation-card";

        const title = document.createElement("h3");
        title.textContent = quote.requirementName;

        const id = document.createElement("p");
        id.textContent = "Quotation #" + quote.id + " · " + quote.status;

        const price = document.createElement("div");
        price.className = "quotation-price";
        price.textContent = formatCurrency(quote.price);

        const quantity = document.createElement("p");
        quantity.textContent = "Unit price: " + money(quote.unit_price);

        const delivery = document.createElement("p");
        delivery.textContent = "Delivery: " + quote.delivery;

        const warranty = document.createElement("p");
        warranty.textContent = "Warranty: " + (quote.warranty || "Not specified");

        const notes = document.createElement("p");
        notes.textContent = "Details: " + (quote.notes || "No additional details");

        card.append(title, id, price, quantity, delivery, warranty, notes);

        container.appendChild(card);
    });

    updateStats();
}

document.getElementById("save-categories").addEventListener("click", async () => {
    try {
        const user = await api("/auth/me/categories", {method: "PUT", json: {categories: selectedCategories}});
        selectedCategories = user.supply_categories;
        renderRequirements();
        document.getElementById("feedback").textContent = "Supply categories saved.";
    } catch (error) { reportError(error); }
});

document.getElementById("search-input")
    .addEventListener("input", renderRequirements);

document.getElementById("category-filter")
    .addEventListener("change", renderRequirements);

document.getElementById("matching-only").addEventListener("click", event => {
    matchingOnly = !matchingOnly;
    event.currentTarget.textContent = matchingOnly
        ? "Show All Requirements"
        : "My Categories Only";

    event.currentTarget.classList.toggle("button-primary", matchingOnly);
    renderRequirements();
});

document.getElementById("quote-image").addEventListener("change", event => {
    const file = event.target.files[0];
    const preview = document.getElementById("image-preview");


    if (!file) {
        preview.removeAttribute("src");
        preview.style.display = "none";
        return;
    }

    if (!file.type.startsWith("image/")) {
        alert("Please select an image file.");
        event.target.value = "";
        preview.style.display = "none";
        return;
    }

    if (file.size > 5 * 1024 * 1024) {
        alert("Please select an image smaller than 5 MB.");
        event.target.value = "";
        preview.style.display = "none";
        return;
    }

    const reader = new FileReader();

    reader.onload = () => {
        preview.src = reader.result;
        preview.style.display = "block";
    };

    reader.readAsDataURL(file);
});

async function loadSupplierData() {
    const [all, mine] = await Promise.all([api("/requirements"), api("/quotations/mine")]);
    const byId = new Map(all.map(r => [r.id, r]));
    const submitted = new Set(mine.map(q => q.requirement_id));
    const now = new Date();
    const today = [now.getFullYear(), String(now.getMonth() + 1).padStart(2, "0"),
        String(now.getDate()).padStart(2, "0")].join("-");
    requirements = all.filter(r => r.status === "Open" && r.deadline >= today && !submitted.has(r.id))
        .map(r => ({...r, name: r.product_name, specs: r.description}));
    quotations = mine.map(q => ({...q, requirementName: byId.get(q.requirement_id)?.product_name || "Requirement #" + q.requirement_id,
        price: q.total_price, delivery: q.delivery_days + " days", warranty: q.warranty_years + " years"}));
    renderRequirements();
    renderQuotations();
}

const quoteForm = document.getElementById("quote-form");
wireAction(quoteForm, async () => {
    const value = id => document.getElementById(id).value.trim();
    await api("/requirements/" + value("quote-requirement") + "/quotations", {method: "POST", json: {
        unit_price: value("quote-price"), brand: value("quote-brand"),
        model: value("quote-model"), spec_match: value("quote-match"),
        delivery_days: Number(value("quote-delivery")), warranty_years: Number(value("quote-warranty")),
        notes: value("quote-notes")
    }});
    quoteForm.reset();
    const preview = document.getElementById("image-preview");
    preview.removeAttribute("src");
    preview.style.display = "none";
    await loadSupplierData();
    document.getElementById("quotations-section").scrollIntoView();
});

document.querySelectorAll(".nav-item").forEach(button => {
    button.addEventListener("click", () => {
        document.querySelectorAll(".nav-item").forEach(item =>
            item.classList.remove("active")
        );

        button.classList.add("active");

        document.getElementById(button.dataset.target).scrollIntoView({
            behavior: "smooth"
        });
    });
});

requireAccount("DISTRIBUTOR").then(async user => {
    if (!user) return;
    selectedCategories = user.supply_categories;
    renderCategories();
    await Promise.all([loadSupplierData(), renderOrders("DISTRIBUTOR")]);
}).catch(reportError);
