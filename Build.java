// Compiles src/ into out/. Run with: java Build.java  (works even when the javac command is missing)
import javax.tools.*;
import java.nio.file.*;
import java.util.*;
import java.util.stream.*;

public class Build {
    public static void main(String[] args) throws Exception {
        JavaCompiler compiler = ToolProvider.getSystemJavaCompiler();          // the JDK's compiler
        if (compiler == null) throw new IllegalStateException("This Java has no compiler. Install a JDK 11.");
        List<String> options = new ArrayList<>(List.of("--release", "11", "-d", "out"));
        try (Stream<Path> files = Files.walk(Paths.get("src"))) {              // find every .java file
            files.map(Path::toString).filter(f -> f.endsWith(".java")).forEach(options::add);
        }
        int result = compiler.run(null, null, null, options.toArray(new String[0]));
        System.out.println(result == 0 ? "Build OK" : "Build failed");
        System.exit(result);
    }
}
