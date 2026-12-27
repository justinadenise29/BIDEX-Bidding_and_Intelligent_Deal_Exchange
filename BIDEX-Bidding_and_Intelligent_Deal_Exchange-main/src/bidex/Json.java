package bidex;                                   // all backend classes share this package

import java.math.BigDecimal;                       // exact decimals for money
import java.util.*;                                // Map, List, LinkedHashMap, ArrayList

/** Minimal JSON reader and writer, so the project needs no JSON library. */
final class Json {
    private final String s;                        // text being parsed
    private int i;                                 // current position
    private int depth;                             // nesting level, to stop abusive input

    private Json(String s) { this.s = s; }         // only parse() creates instances

    /** Turns request text into a Map; anything else is a client error. */
    @SuppressWarnings("unchecked")
    static Map<String, Object> parse(String text) {
        try {
            Json p = new Json(text);               // new parser over the text
            Object v = p.value();                  // read one value
            p.space();                             // skip trailing blanks
            if (p.i == text.length() && v instanceof Map) return (Map<String, Object>) v;
        } catch (RuntimeException ignored) { }     // malformed input falls through
        throw new ApiError(422, "Invalid JSON body");
    }

    private void space() {                         // skip whitespace
        while (i < s.length() && Character.isWhitespace(s.charAt(i))) i++;
    }

    private boolean eat(char c) {                  // consume c if it is next
        space();
        if (i < s.length() && s.charAt(i) == c) { i++; return true; }
        return false;
    }

    private void need(char c) {                    // c must be next
        if (!eat(c)) throw new IllegalArgumentException("expected " + c);
    }

    private Object value() {                       // read any JSON value
        if (++depth > 20) throw new IllegalArgumentException("too deep");
        Object v;
        if (eat('{')) {                            // object
            Map<String, Object> m = new LinkedHashMap<>();
            if (!eat('}')) {
                do { need('"'); String k = string(); need(':'); m.put(k, value()); } while (eat(','));
                need('}');
            }
            v = m;
        } else if (eat('[')) {                     // array
            List<Object> l = new ArrayList<>();
            if (!eat(']')) {
                do l.add(value()); while (eat(','));
                need(']');
            }
            v = l;
        } else if (eat('"')) {                     // string
            v = string();
        } else {                                   // number, true, false or null
            int start = i;
            while (i < s.length() && ",}] \t\r\n".indexOf(s.charAt(i)) < 0) i++;
            String w = s.substring(start, i);
            if (w.equals("null")) v = null;
            else if (w.equals("true") || w.equals("false")) v = Boolean.valueOf(w);
            else v = new BigDecimal(w);            // throws on rubbish
        }
        depth--;
        return v;
    }

    private String string() {                      // the opening quote is already consumed
        StringBuilder b = new StringBuilder();
        while (true) {
            char c = s.charAt(i++);                // throws if the string never ends
            if (c == '"') return b.toString();
            if (c != '\\') { b.append(c); continue; }
            char e = s.charAt(i++);                // escape sequence
            if (e == 'n') b.append('\n');
            else if (e == 't') b.append('\t');
            else if (e == 'r') b.append('\r');
            else if (e == 'b') b.append('\b');
            else if (e == 'f') b.append('\f');
            else if (e == 'u') { b.append((char) Integer.parseInt(s.substring(i, i + 4), 16)); i += 4; }
            else b.append(e);                      // \" \\ \/
        }
    }

    /** Turns maps, lists and values into JSON text. BigDecimal becomes a string to keep precision. */
    static String write(Object o) {
        if (o == null) return "null";
        if (o instanceof Boolean || o instanceof Integer || o instanceof Long || o instanceof Double) return o.toString();
        if (o instanceof Map) {
            StringJoiner j = new StringJoiner(",", "{", "}");
            ((Map<?, ?>) o).forEach((k, v) -> j.add(write(String.valueOf(k)) + ":" + write(v)));
            return j.toString();
        }
        if (o instanceof List) {
            StringJoiner j = new StringJoiner(",", "[", "]");
            ((List<?>) o).forEach(v -> j.add(write(v)));
            return j.toString();
        }
        StringBuilder b = new StringBuilder("\"");  // everything else is written as a string
        for (char c : o.toString().toCharArray()) {
            if (c == '"' || c == '\\') b.append('\\').append(c);
            else if (c < 32) b.append(String.format("\\u%04x", (int) c));
            else b.append(c);
        }
        return b.append('"').toString();
    }
}
