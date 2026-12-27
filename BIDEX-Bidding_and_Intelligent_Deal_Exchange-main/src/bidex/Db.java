package bidex;

import java.sql.*;                                 // JDBC: Connection, PreparedStatement, ResultSet
import java.util.*;

/** Small JDBC helper. Every value goes in through "?" placeholders, which prevents SQL injection. */
final class Db {
    private static String url, user, password;     // set once at startup

    static void configure(String u, String n, String p) { url = u; user = n; password = p; }

    static Connection open() throws SQLException { // one connection per operation
        return DriverManager.getConnection(url, user, password);
    }

    private static PreparedStatement prepare(Connection c, String sql, Object... args) throws SQLException {
        PreparedStatement ps = c.prepareStatement(sql, Statement.RETURN_GENERATED_KEYS);
        for (int i = 0; i < args.length; i++) ps.setObject(i + 1, args[i]);   // JDBC counts from 1
        return ps;
    }

    /** SELECT: each row becomes a map of column name to value, ready to send as JSON. */
    static List<Map<String, Object>> query(String sql, Object... args) throws SQLException {
        try (Connection c = open();                // try-with-resources closes automatically
             PreparedStatement ps = prepare(c, sql, args);
             ResultSet rs = ps.executeQuery()) {
            ResultSetMetaData md = rs.getMetaData();
            List<Map<String, Object>> rows = new ArrayList<>();
            while (rs.next()) {
                Map<String, Object> row = new LinkedHashMap<>();
                for (int i = 1; i <= md.getColumnCount(); i++) row.put(md.getColumnLabel(i), rs.getObject(i));
                rows.add(row);
            }
            return rows;
        }
    }

    /** First row, or a 404 with the given message. */
    static Map<String, Object> one(String notFound, String sql, Object... args) throws SQLException {
        List<Map<String, Object>> rows = query(sql, args);
        if (rows.isEmpty()) throw new ApiError(404, notFound);
        return rows.get(0);
    }

    /** INSERT, UPDATE or DELETE. Returns the generated id for inserts, otherwise 0. */
    static long update(String sql, Object... args) throws SQLException {
        try (Connection c = open(); PreparedStatement ps = prepare(c, sql, args)) {
            ps.executeUpdate();
            try (ResultSet keys = ps.getGeneratedKeys()) { return keys.next() ? keys.getLong(1) : 0; }
        }
    }

    /** Calls the accept_quotation stored procedure. */
    static void accept(long quoteId, long customerId) throws SQLException {
        try (Connection c = open(); PreparedStatement cs = c.prepareStatement("CALL accept_quotation(?, ?)")) {
            cs.setLong(1, quoteId);
            cs.setLong(2, customerId);
            cs.execute();
        }
    }

    /** Replaces a supplier's categories inside one transaction. */
    static void saveCategories(long userId, List<?> names) throws SQLException {
        try (Connection c = open()) {
            c.setAutoCommit(false);                // start transaction
            try {
                try (PreparedStatement d = prepare(c, "DELETE FROM supplier_categories WHERE user_id = ?", userId)) {
                    d.executeUpdate();
                }
                for (Object name : new LinkedHashSet<Object>(names)) {      // set removes duplicates
                    try (PreparedStatement in = prepare(c, "INSERT INTO supplier_categories VALUES (?, ?)",
                            userId, String.valueOf(name))) {
                        in.executeUpdate();
                    }
                }
                c.commit();                        // keep all changes
            } catch (SQLException e) {
                c.rollback();                      // or none of them
                throw e;
            }
        }
    }
}
