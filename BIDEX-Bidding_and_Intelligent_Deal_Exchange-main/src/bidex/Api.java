package bidex;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.sql.SQLException;
import java.time.LocalDate;
import java.util.*;

/** All REST endpoints. Paths and JSON names match what the frontend already calls. */
final class Api {
    private static final String REQ = "SELECT r.*, GREATEST(DATEDIFF(r.deadline, CURDATE()), 0) AS days_left "
            + "FROM requirements r";                                   // days_left is computed, not stored

    /** Routes one request. "auth" is the Authorization header; "body" is the raw request text. */
    static Object handle(String method, String path, Map<String, String> query, String auth, String body)
            throws SQLException {
        String route = method + " " + path.replaceAll("/\\d+(?=/|$)", "/{id}");   // numbers become {id}
        long id = 0;                                                   // the number in the path, if any
        for (String part : path.split("/")) if (part.matches("\\d{1,18}")) id = Long.parseLong(part);

        if (route.equals("POST /auth/register")) return register(Json.parse(body));   // public
        if (route.equals("POST /auth/login")) return login(form(body));               // public

        if (auth == null || !auth.startsWith("Bearer ")) throw new ApiError(401, "Not authenticated");
        long uid;
        try { uid = Security.userId(auth.substring(7)); }
        catch (NumberFormatException e) { throw new ApiError(401, "Invalid or expired token"); }
        Map<String, Object> me = user(uid);                            // the logged-in user
        String role = (String) me.get("role");

        switch (route) {
            case "GET /auth/me":
                return me;

            case "PUT /auth/me/categories": {                          // supplier's categories
                require(role, "DISTRIBUTOR");
                Object list = Json.parse(body).get("categories");
                if (!(list instanceof List) || ((List<?>) list).size() > 32) throw new ApiError(422, "categories must be a list");
                Db.saveCategories(uid, (List<?>) list);
                return user(uid);
            }

            case "POST /requirements":
                require(role, "CUSTOMER");
                return createRequirement(uid, Json.parse(body));

            case "GET /requirements": {                                // list with optional filters
                StringBuilder sql = new StringBuilder(REQ + " WHERE 1=1");
                List<Object> args = new ArrayList<>();
                for (String f : new String[] {"category", "location", "status"}) {   // fixed column names
                    if (query.containsKey(f)) { sql.append(" AND r.").append(f).append(" = ?"); args.add(query.get(f)); }
                }
                if ("true".equals(query.get("mine_only"))) { sql.append(" AND r.customer_id = ?"); args.add(uid); }
                List<Map<String, Object>> rows = Db.query(sql + " ORDER BY r.id DESC", args.toArray());
                rows.forEach(r -> hideBudget(r, uid));
                return rows;
            }

            case "GET /requirements/{id}": {
                Map<String, Object> r = requirement(id);
                hideBudget(r, uid);
                r.put("quotation_count", Db.one("Not found",
                        "SELECT COUNT(*) AS n FROM quotations WHERE requirement_id = ?", id).get("n"));
                return r;
            }

            case "POST /requirements/{id}/close": {
                require(role, "CUSTOMER");
                owned(id, uid);
                Db.update("UPDATE requirements SET status = 'Closed' WHERE id = ? AND status = 'Open'", id);
                return requirement(id);
            }

            case "POST /requirements/{id}/quotations":
                require(role, "DISTRIBUTOR");
                return createQuotation(id, uid, Json.parse(body));

            case "GET /quotations/mine":
                require(role, "DISTRIBUTOR");
                return Db.query("SELECT * FROM v_quotations WHERE distributor_id = ? ORDER BY id DESC", uid);

            case "GET /requirements/{id}/quotations":
                owned(id, uid);                                        // only the owner sees all quotes
                return Db.query("SELECT * FROM v_quotations WHERE requirement_id = ? ORDER BY id", id);

            case "GET /requirements/{id}/quotations/compare": {
                owned(id, uid);
                List<Map<String, Object>> rows = Db.query(             // the view computes the score
                        "SELECT * FROM v_quote_scores WHERE requirement_id = ? ORDER BY score DESC, id", id);
                if (rows.isEmpty()) throw new ApiError(404, "No quotations to compare yet");
                for (Map<String, Object> r : rows) {                   // send score and rating as numbers
                    r.put("score", ((Number) r.get("score")).doubleValue());
                    r.put("rating", ((Number) r.get("rating")).doubleValue());
                    r.put("recommended", r == rows.get(0));            // top row is recommended
                }
                Map<String, Object> out = new LinkedHashMap<>();
                out.put("requirement_id", id);
                out.put("recommended_quotation_id", rows.get(0).get("id"));
                out.put("quotations", rows);
                return out;
            }

            case "POST /quotations/{id}/accept":
                require(role, "CUSTOMER");
                Db.accept(id, uid);                                    // stored procedure does the work
                return Db.one("Quotation not found", "SELECT * FROM v_quotations WHERE id = ?", id);

            case "POST /orders":
                require(role, "CUSTOMER");
                return createOrder(uid, Json.parse(body));

            case "GET /orders": {                                      // only orders you are part of
                List<Object> args = new ArrayList<>(List.of(uid, uid));
                String sql = "SELECT * FROM v_orders WHERE (customer_id = ? OR distributor_id = ?)";
                if (query.containsKey("status_filter")) { sql += " AND status = ?"; args.add(query.get("status_filter")); }
                return Db.query(sql + " ORDER BY id DESC", args.toArray());
            }

            case "GET /orders/{id}":
                return order(id, uid);

            case "PATCH /orders/{id}/status": {
                Map<String, Object> o = order(id, uid);
                String next = text(Json.parse(body), "status", 1, 20);
                if (!List.of("In Progress", "Delivered", "Cancelled").contains(next)) throw new ApiError(422, "Unknown status");
                if (role.equals("CUSTOMER") && !(next.equals("Cancelled") && "Pending".equals(o.get("status"))))
                    throw new ApiError(403, "Customers can only cancel pending orders");
                if (next.equals(o.get("status"))) throw new ApiError(409, "Order already has that status");
                Db.update("UPDATE orders SET status = ? WHERE id = ?", next, id);   // trigger validates the move
                return order(id, uid);
            }

            case "PATCH /orders/{id}/address": {
                require(role, "CUSTOMER");
                if (!"Pending".equals(order(id, uid).get("status"))) throw new ApiError(409, "Order is no longer pending");
                Db.update("UPDATE orders SET delivery_address = ? WHERE id = ?",
                        text(Json.parse(body), "delivery_address", 1, 500), id);
                return order(id, uid);
            }

            case "POST /orders/{id}/pay": {                            // placeholder: no real payment
                require(role, "CUSTOMER");
                if ("Cancelled".equals(order(id, uid).get("status"))) throw new ApiError(409, "Order is cancelled");
                Db.update("UPDATE orders SET payment_status = 'Paid' WHERE id = ?", id);
                return order(id, uid);
            }

            case "POST /orders/{id}/review": {                         // new: rate the supplier
                require(role, "CUSTOMER");
                if (!"Delivered".equals(order(id, uid).get("status"))) throw new ApiError(409, "Only delivered orders can be rated");
                Db.update("INSERT INTO reviews (order_id, stars) VALUES (?, ?)", id, whole(Json.parse(body), "stars", 1, 5));
                return order(id, uid);
            }

            default:
                throw new ApiError(404, "Not found");
        }
    }

    private static Map<String, Object> register(Map<String, Object> b) throws SQLException {
        String name = text(b, "name", 1, 120);
        String email = text(b, "email", 3, 255).toLowerCase(Locale.ROOT);
        if (!email.matches("[^@\\s]+@[^@\\s]+\\.[^@\\s]+")) throw new ApiError(422, "Enter a valid email address");
        Object pw = b.get("password");
        if (!(pw instanceof String) || ((String) pw).length() < 8 || ((String) pw).length() > 128)
            throw new ApiError(422, "Password must be 8 to 128 characters");
        String role = b.get("role") == null ? "CUSTOMER" : String.valueOf(b.get("role"));
        if (!role.equals("CUSTOMER") && !role.equals("DISTRIBUTOR")) throw new ApiError(422, "Unknown role");
        String salt = Security.newSalt();
        long id = Db.update("INSERT INTO users (name, email, password_hash, salt, role, company, phone) "
                        + "VALUES (?, ?, ?, ?, ?, ?, ?)", name, email, Security.hash((String) pw, salt), salt, role,
                text(b, "company", 0, 200), text(b, "phone", 0, 30));  // duplicate email is caught by UNIQUE
        return user(id);
    }

    private static final Map<String, long[]> FAILS = new java.util.concurrent.ConcurrentHashMap<>();   // email -> count, since

    private static Map<String, Object> login(Map<String, String> f) throws SQLException {
        String who = f.getOrDefault("username", "").trim().toLowerCase(Locale.ROOT);
        long now = System.currentTimeMillis();
        FAILS.values().removeIf(v -> now - v[1] > 900_000);                    // forget after 15 minutes
        if (FAILS.containsKey(who) && FAILS.get(who)[0] >= 5)
            throw new ApiError(429, "Too many attempts. Try again in 15 minutes.");
        List<Map<String, Object>> rows = Db.query("SELECT id, password_hash, salt FROM users WHERE email = ?",
                f.getOrDefault("username", "").trim().toLowerCase(Locale.ROOT));
        String salt = rows.isEmpty() ? "0".repeat(32) : (String) rows.get(0).get("salt");
        String hash = Security.hash(f.getOrDefault("password", ""), salt);    // hash even for unknown emails
        if (rows.isEmpty() || !Security.same(hash, (String) rows.get(0).get("password_hash")))
        {
            FAILS.merge(who, new long[] {1, now}, (a, b) -> new long[] {a[0] + 1, a[1]});
            throw new ApiError(401, "Invalid email or password");
        }
        FAILS.remove(who);                                                     // success resets the count
        long id = ((Number) rows.get(0).get("id")).longValue();
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("access_token", Security.token(id));
        out.put("token_type", "bearer");
        out.put("user", user(id));
        return out;
    }

    private static Map<String, Object> user(long id) throws SQLException {    // never selects the hash
        Map<String, Object> u = Db.one("User not found",
                "SELECT id, name, email, role, company, phone, created_at FROM users WHERE id = ?", id);
        List<Object> cats = new ArrayList<>();
        for (Map<String, Object> r : Db.query("SELECT category FROM supplier_categories WHERE user_id = ?", id))
            cats.add(r.get("category"));
        u.put("supply_categories", cats);                                     // the seller page needs this
        return u;
    }

    private static Map<String, Object> createRequirement(long uid, Map<String, Object> b) throws SQLException {
        BigDecimal budget = b.get("budget") == null ? null : money(b, "budget", "999999999999.99");
        long id = Db.update("INSERT INTO requirements (customer_id, product_name, category, quantity, unit, location, "
                        + "budget, description, deadline) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                uid, text(b, "product_name", 1, 200), text(b, "category", 1, 80), whole(b, "quantity", 1, 1_000_000),
                b.get("unit") == null ? "units" : text(b, "unit", 1, 30), text(b, "location", 1, 120), budget,
                text(b, "description", 0, 1500), LocalDate.now().plusDays(whole(b, "deadline_days", 1, 365)).toString());
        return requirement(id);
    }

    private static Map<String, Object> createQuotation(long reqId, long uid, Map<String, Object> b) throws SQLException {
        requirement(reqId);                                                   // 404 if it does not exist
        String match = b.get("spec_match") == null ? "Full" : text(b, "spec_match", 1, 10);
        long id = Db.update("INSERT INTO quotations (requirement_id, distributor_id, unit_price, brand, model, "
                        + "warranty_years, delivery_days, spec_match, notes) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                reqId, uid, money(b, "unit_price", "9999999999.99"), text(b, "brand", 1, 120), text(b, "model", 0, 120),
                whole(b, "warranty_years", 0, 50), whole(b, "delivery_days", 1, 730), match, text(b, "notes", 0, 2000));
        return Db.one("Quotation not found", "SELECT * FROM v_quotations WHERE id = ?", id);
    }

    private static Map<String, Object> createOrder(long uid, Map<String, Object> b) throws SQLException {
        long quoteId = whole(b, "quotation_id", 1, Integer.MAX_VALUE);
        Map<String, Object> q = Db.one("Quotation not found", "SELECT q.status, q.delivery_days, q.total_price, "
                + "r.customer_id FROM v_quotations q JOIN requirements r ON r.id = q.requirement_id WHERE q.id = ?", quoteId);
        if (((Number) q.get("customer_id")).longValue() != uid) throw new ApiError(403, "Not your requirement");
        if (!"Accepted".equals(q.get("status"))) throw new ApiError(409, "Only accepted quotations can be ordered");
        BigDecimal fee = ((BigDecimal) q.get("total_price")).multiply(new BigDecimal("0.008"))   // 0.8% fee
                .setScale(2, RoundingMode.HALF_EVEN);
        long id = Db.update("INSERT INTO orders (quotation_id, platform_fee, delivery_address, expected_delivery) "
                        + "VALUES (?, ?, ?, ?)", quoteId, fee, text(b, "delivery_address", 1, 500),
                LocalDate.now().plusDays(((Number) q.get("delivery_days")).longValue()).toString());
        return order(id, uid);                                                // UNIQUE stops duplicates
    }

    private static Map<String, Object> requirement(long id) throws SQLException {
        return Db.one("Requirement not found", REQ + " WHERE r.id = ?", id);
    }

    private static void owned(long reqId, long uid) throws SQLException {     // ownership check
        if (((Number) requirement(reqId).get("customer_id")).longValue() != uid)
            throw new ApiError(403, "Not your requirement");
    }

    private static Map<String, Object> order(long id, long uid) throws SQLException {
        return Db.one("Order not found",                                      // others get "not found"
                "SELECT * FROM v_orders WHERE id = ? AND (customer_id = ? OR distributor_id = ?)", id, uid, uid);
    }

    private static void hideBudget(Map<String, Object> r, long uid) {         // suppliers must not see it
        if (((Number) r.get("customer_id")).longValue() != uid) r.put("budget", null);
    }

    private static void require(String role, String needed) {                 // role check
        if (!needed.equals(role)) throw new ApiError(403, "Access denied for role " + role);
    }

    private static String text(Map<String, Object> b, String key, int min, int max) {   // validated string
        Object v = b.get(key) == null ? "" : b.get(key);
        String s = v instanceof String ? ((String) v).trim() : null;
        if (s == null || s.length() < min || s.length() > max)
            throw new ApiError(422, key + " must be " + min + " to " + max + " characters");
        return s;
    }

    private static BigDecimal number(Map<String, Object> b, String key) {     // accepts 5 or "5"
        try {
            BigDecimal n = new BigDecimal(String.valueOf(b.get(key)));
            if (n.precision() - n.scale() <= 15 && n.scale() <= 10) return n;  // reject absurd sizes
        } catch (NumberFormatException ignored) { }
        throw new ApiError(422, key + " must be a valid number");
    }

    private static int whole(Map<String, Object> b, String key, int min, int max) {    // validated integer
        BigDecimal n = number(b, key);
        if (n.stripTrailingZeros().scale() > 0 || n.compareTo(BigDecimal.valueOf(min)) < 0
                || n.compareTo(BigDecimal.valueOf(max)) > 0)
            throw new ApiError(422, key + " must be a whole number from " + min + " to " + max);
        return n.intValue();
    }

    private static BigDecimal money(Map<String, Object> b, String key, String max) {   // validated amount
        BigDecimal n = number(b, key).setScale(2, RoundingMode.HALF_EVEN);
        if (n.signum() <= 0 || n.compareTo(new BigDecimal(max)) > 0) throw new ApiError(422, key + " is out of range");
        return n;
    }

    /** Decodes "a=1&b=2" (login form and query strings). */
    static Map<String, String> form(String raw) {
        Map<String, String> m = new HashMap<>();
        if (raw == null) return m;
        for (String pair : raw.split("&")) {
            String[] kv = pair.split("=", 2);
            try {
                if (kv.length == 2 && !kv[1].isEmpty()) m.put(URLDecoder.decode(kv[0], StandardCharsets.UTF_8),
                        URLDecoder.decode(kv[1], StandardCharsets.UTF_8));
            } catch (IllegalArgumentException e) { throw new ApiError(422, "Invalid encoding"); }
        }
        return m;
    }
}
