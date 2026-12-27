# What changed

The new backend and SQL files carry comments beside the lines, so read those for line-level detail. This file covers why, and every frontend edit.

This compares the earlier Spring Boot backend with this one.

## Backend
| Old (Spring Boot) | New | Why |
|---|---|---|
| Java 17, Spring | `Main.java`, JDK web server | Runs on Java 11; serves website and API on one port |
| Controllers | `Api.java` | One `switch` with a `case` per endpoint |
| JPA entities and repositories | `Db.java` + SQL | Handwritten SQL shows the DBMS work |
| DTO validation | `text`, `whole`, `money` in `Api.java` | Length and range limits on inputs |
| Security classes, JWT library | `Security.java` | PBKDF2 passwords, HMAC-signed tokens (not standard JWT) |
| Jackson | `Json.java` | No library needed |
| SQLite, auto-created tables | `database/*.sql` | MySQL with keys and constraints |

Behaviour changes:
- `supply_categories` and `budget` now work.
- Budget is shown only to the customer who owns the requirement.
- A quotation can be accepted after bidding is closed.
- Supplier rating comes from new order reviews.
- Someone else's order now returns "not found" instead of "access denied".
- Admin and support accounts, `create-staff`, Swagger `/docs`, the `deadline_within_days` and `newest_first` filters, and free-form `specifications` were **not** carried over. The website uses none of them.
- The old Java tests do not apply to this version, and no new test suite was written.

## Frontend, line by line

### web/seller-dashboard.html (two new form fields)
| Line added | Meaning |
|---|---|
| `<div class="form-group">` | Wrapper so the field matches the form layout |
| `<label for="quote-model">Model</label>` | Caption tied to the input |
| `<input id="quote-model" maxlength="120">` | Optional model, limited to the column size |
| `<label for="quote-match">Specification match *</label>` | Caption for the dropdown |
| `<select id="quote-match">` | Dropdown the script reads |
| `<option value="Full">Full</option>` | Default: meets all specifications |
| `<option value="Partial">Partial</option>` | Score is reduced by 10% |

### web/js/seller-dashboard.js
| Line added | Meaning |
|---|---|
| `model: value("quote-model"), spec_match: value("quote-match"),` | Sends both new fields with the quotation |

### web/js/quotation-comparison.js
| Line now | Meaning |
|---|---|
| `if (q.recommended && requirement.status !== "Awarded")` | Keeps the "Recommended" badge after bidding closes |
| `if (requirement.status !== "Awarded") {` | Shows "Accept quotation" for Open and Closed requirements |

### web/js/orders.js (supplier rating)
| Line added | Meaning |
|---|---|
| `if (order.stars) card.append(...)` | Already rated: show the stars |
| `else if (role === "CUSTOMER" && order.status === "Delivered") {` | Only customers rate, and only delivered orders |
| `const select = element("select");` | Creates the star dropdown |
| `select.setAttribute("aria-label", "Stars for this supplier");` | Names it for screen readers |
| `for (const n of [5, 4, 3, 2, 1]) select.append(...)` | Adds choices 5 down to 1 |
| `const rate = element("button", "Rate supplier", ...)` | Creates the button |
| `rate.addEventListener("click", async () => {` | Runs when clicked |
| `rate.disabled = true;` | Prevents double submission |
| `await api("/orders/" + order.id + "/review", ...)` | Saves the rating |
| `await renderOrders(role);` | Redraws the list |
| `} catch (error) { reportError(error); rate.disabled = false; }` | Shows the error and allows retry |
| `card.append(select, rate);` | Puts both on the order card |

## Not done
Live auction and bid revision, real payments, notifications, password reset, file uploads, HTTPS inside the app (use a reverse proxy).

## Deployment additions
Docker files, settings from environment variables, `/health`, security headers, a 5-try login lockout, and a CI smoke test.
