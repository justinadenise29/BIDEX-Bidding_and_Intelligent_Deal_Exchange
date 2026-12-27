const form = document.querySelector("form");
const isCustomer = form.id === "customerLoginForm";
const role = isCustomer ? "CUSTOMER" : "DISTRIBUTOR";
const dashboard = isCustomer ? "customer-dashboard.html" : "seller-dashboard.html";
const password = document.getElementById("password");
const nameInput = document.getElementById("name");
const toggle = document.getElementById("toggle-mode");
let registering = false;

toggle.addEventListener("click", () => {
    registering = !registering;
    nameInput.closest("div").hidden = !registering;
    nameInput.required = registering;
    password.autocomplete = registering ? "new-password" : "current-password";
    password.minLength = registering ? 8 : 1;
    form.querySelector('[type="submit"]').textContent = registering ? "Create account" : "Login";
    document.querySelector("h2").textContent = (isCustomer ? "Customer" : "Supplier") +
        (registering ? " registration" : " login");
    toggle.textContent = registering ? "Use an existing account" : "Create a new account";
    document.getElementById("feedback").textContent = "";
});

wireAction(form, async () => {
    const email = document.getElementById("email").value.trim();
    if (registering) {
        await api("/auth/register", {method: "POST", json: {
            name: nameInput.value.trim(), email, password: password.value, role
        }});
    }
    const result = await api("/auth/login", {method: "POST",
        form: new URLSearchParams({username: email, password: password.value})});
    if (result.user.role !== role) throw new Error("This account uses the other portal. Return home and choose its role.");
    sessionStorage.setItem(sessionKey, result.access_token);
    location.assign(dashboard);
});
