// The website and the API share one origin.
const sessionKey = "bidex.session";

async function api(path, {method = "GET", json, form} = {}) {
    const headers = {};
    const token = sessionStorage.getItem(sessionKey);
    if (token) headers.Authorization = "Bearer " + token;
    if (json !== undefined) headers["Content-Type"] = "application/json";
    const response = await fetch(path, {
        method, headers, body: form || (json === undefined ? undefined : JSON.stringify(json))
    });
    const data = await response.json().catch(() => ({}));
    if (!response.ok) {
        if (response.status === 401 && token && path !== "/auth/login") {
            sessionStorage.removeItem(sessionKey);
            location.replace(document.body.dataset.login || "index.html");
        }
        const detail = Array.isArray(data.detail)
            ? data.detail.map(e => e.loc.slice(1).join(".") + " — " + e.msg).join("\n")
            : data.detail;
        const error = new Error(detail || "Request failed (" + response.status + ").");
        error.status = response.status;
        throw error;
    }
    return data;
}

async function requireAccount(role) {
    const login = role === "CUSTOMER" ? "customer-login.html" : "seller-login.html";
    document.body.dataset.login = login;
    if (!sessionStorage.getItem(sessionKey)) {
        location.replace(login);
        return null;
    }
    const user = await api("/auth/me");
    if (user.role !== role) {
        location.replace(login);
        return null;
    }
    const name = document.querySelector(".profile strong");
    if (name) name.textContent = user.company || user.name;
    return user;
}

function reportError(error) {
    const message = document.getElementById("feedback");
    if (message) {
        message.textContent = error.message;
        message.scrollIntoView({block: "nearest"});
    }
}

function wireAction(form, action) {
    form.addEventListener("submit", async event => {
        event.preventDefault();
        const button = form.querySelector('[type="submit"]');
        button.disabled = true;
        document.getElementById("feedback").textContent = "";
        try { await action(); } catch (error) { reportError(error); }
        finally { button.disabled = false; }
    });
}

function element(tag, text, className) {
    const el = document.createElement(tag);
    if (text !== undefined) el.textContent = text;
    if (className) el.className = className;
    return el;
}

function money(value) {
    return Number(value).toLocaleString("en-IN", {style: "currency", currency: "INR"});
}

document.querySelectorAll("[data-logout]").forEach(button => {
    button.addEventListener("click", () => {
        sessionStorage.removeItem(sessionKey);
        location.assign("index.html");
    });
});
