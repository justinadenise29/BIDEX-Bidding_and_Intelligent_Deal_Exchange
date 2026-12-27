package bidex;

import com.sun.net.httpserver.HttpExchange;        // web server built into the JDK
import com.sun.net.httpserver.HttpServer;
import java.io.*;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.sql.SQLException;
import java.util.*;
import java.util.concurrent.Executors;

/** Starts one server that serves both the website (/app/) and the API. */
public class Main {
    private static final Path WEB = Paths.get("web").toAbsolutePath().normalize();   // frontend folder

    public static void main(String[] args) throws IOException {
        Properties p = new Properties();                                       // local config from setup.sh
        Path config = Paths.get("config.properties");
        if (Files.exists(config)) try (Reader r = Files.newBufferedReader(config)) { p.load(r); }
        Db.configure(setting(p, "DB_URL", "db.url", null), setting(p, "DB_USER", "db.user", null),
                setting(p, "DB_PASSWORD", "db.password", null));
        Security.configure(setting(p, "SECRET_KEY", "secret", null));
        int port = Integer.parseInt(setting(p, "PORT", "port", "8080"));
        String host = setting(p, "HOST", "host", "127.0.0.1");                 // containers use 0.0.0.0
        HttpServer server = HttpServer.create(new InetSocketAddress(host, port), 0);
        server.createContext("/", Main::serve);                                // every request comes here
        server.setExecutor(Executors.newFixedThreadPool(8));                   // 8 requests at once
        server.start();
        System.out.println("BIDEX running at http://127.0.0.1:" + port + "/app/");
    }

    /** An environment variable wins over config.properties; a missing required value stops startup. */
    private static String setting(Properties p, String env, String key, String fallback) {
        String v = System.getenv(env);
        if (v == null || v.isEmpty()) v = p.getProperty(key, fallback);
        if (v == null) throw new IllegalStateException("Set " + env + " (or run setup.sh)");
        return v;
    }

    private static void serve(HttpExchange x) throws IOException {
        String path = x.getRequestURI().getPath();
        try {
            if (path.equals("/") || path.equals("/app")) {                     // redirect to the home page
                x.getResponseHeaders().set("Location", "/app/");
                x.sendResponseHeaders(302, -1);
            } else if (path.equals("/health")) {                                // is the database reachable?
                Db.query("SELECT 1");
                send(x, 200, "application/json", "{\"status\":\"ok\"}".getBytes(StandardCharsets.UTF_8));
            } else if (path.startsWith("/app/")) {
                file(x, path.substring(5));                                    // website file
            } else {
                byte[] in = x.getRequestBody().readNBytes(65_537);             // cap request size
                if (in.length > 65_536) throw new ApiError(413, "Request is too large");
                String method = x.getRequestMethod();
                Object out = Api.handle(method, path, Api.form(x.getRequestURI().getRawQuery()),
                        x.getRequestHeaders().getFirst("Authorization"), new String(in, StandardCharsets.UTF_8));
                boolean created = method.equals("POST") && (path.equals("/orders") || path.equals("/requirements")
                        || path.equals("/auth/register") || path.endsWith("/quotations"));
                send(x, created ? 201 : 200, "application/json", Json.write(out).getBytes(StandardCharsets.UTF_8));
            }
        } catch (ApiError e) {
            error(x, e.status, e.getMessage());                                // expected errors
        } catch (SQLException e) {
            String m = String.valueOf(e.getMessage());
            if ("45000".equals(e.getSQLState()) && m.matches("\\d{3}:.*"))     // raised by trigger/procedure
                error(x, Integer.parseInt(m.substring(0, 3)), m.substring(4));
            else if (e.getSQLState() != null && e.getSQLState().startsWith("23") || e.getErrorCode() == 3819)   // key or CHECK violation
                error(x, 409, "That conflicts with existing data or a database rule");
            else { e.printStackTrace(); error(x, 500, "Database error. See the server window."); }
        } catch (Exception e) {
            e.printStackTrace();                                               // details stay on the server
            error(x, 500, "Server error");
        } finally {
            x.close();
        }
    }

    private static void file(HttpExchange x, String name) throws IOException {
        Path f = WEB.resolve(name.isEmpty() ? "index.html" : name).normalize();
        if (!f.startsWith(WEB) || !Files.isRegularFile(f)) throw new ApiError(404, "Not found");  // no "../" escape
        String n = f.toString();
        String type = n.endsWith(".html") ? "text/html" : n.endsWith(".css") ? "text/css"
                : n.endsWith(".js") ? "text/javascript" : "application/octet-stream";
        send(x, 200, type + "; charset=utf-8", Files.readAllBytes(f));
    }

    private static void error(HttpExchange x, int status, String detail) throws IOException {
        send(x, status, "application/json",
                Json.write(Map.of("detail", detail)).getBytes(StandardCharsets.UTF_8));
    }

    private static void send(HttpExchange x, int status, String type, byte[] body) throws IOException {
        x.getResponseHeaders().set("Content-Type", type);
        x.getResponseHeaders().set("X-Content-Type-Options", "nosniff");       // no type guessing
        x.getResponseHeaders().set("X-Frame-Options", "DENY");                 // no embedding in other sites
        x.sendResponseHeaders(status, body.length);                            // status and size first
        x.getResponseBody().write(body);                                       // then the content
    }
}
