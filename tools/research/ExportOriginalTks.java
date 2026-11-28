// Ghidra post-script. Exports analysis only; never launches the target.
import com.google.gson.GsonBuilder;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.Instruction;
import ghidra.program.model.listing.InstructionIterator;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

public class ExportOriginalTks extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] args = getScriptArgs();
        if (args.length < 2) throw new IllegalArgumentException(
            "Usage: ExportOriginalTks.java <output-directory> <exact-entry> [...]");
        Path output = Path.of(args[0]);
        Files.createDirectories(output);
        DecompInterface decompiler = new DecompInterface();
        try {
            if (!decompiler.openProgram(currentProgram))
                throw new IllegalStateException(decompiler.getLastMessage());
            for (int i = 1; i < args.length; i++) {
                Address address = toAddr(args[i]);
                Path file = output.resolve("0x" + address.toString() + ".json");
                if (Files.exists(file)) {
                    JsonObject cached = JsonParser.parseString(Files.readString(file)).getAsJsonObject();
                    if (!currentProgram.getExecutableSHA256().equals(
                            cached.get("target_sha256").getAsString())
                            || !("0x" + address.toString()).equals(
                                cached.get("requested_address").getAsString()))
                        throw new IllegalStateException("Cached record identity mismatch: " + file);
                    println("CACHED " + file);
                    continue;
                }
                JsonObject record = new JsonObject();
                record.addProperty("provider", "Ghidra headless 12.1.4");
                record.addProperty("operation", "exact_function_decompile");
                record.addProperty("target_sha256", currentProgram.getExecutableSHA256());
                record.addProperty("target_name", currentProgram.getName());
                record.addProperty("requested_address", "0x" + address.toString());
                Function function = getFunctionAt(address);
                if (function == null) {
                    record.addProperty("status", "exact_function_not_found");
                    Function containing = getFunctionContaining(address);
                    if (containing != null) record.addProperty("containing_entry",
                        "0x" + containing.getEntryPoint().toString());
                } else {
                    record.addProperty("function_entry", "0x" + function.getEntryPoint().toString());
                    record.addProperty("function_name", function.getName());
                    DecompileResults result = decompiler.decompileFunction(function, 120, monitor);
                    record.addProperty("status", result.decompileCompleted() ? "complete" : "failed");
                    record.addProperty("diagnostic", result.getErrorMessage());
                    if (result.decompileCompleted()) record.addProperty("pseudocode",
                        result.getDecompiledFunction().getC());
                    StringBuilder assembly = new StringBuilder();
                    InstructionIterator instructions = currentProgram.getListing()
                        .getInstructions(function.getBody(), true);
                    while (instructions.hasNext()) {
                        Instruction instruction = instructions.next();
                        assembly.append(instruction.getAddress()).append("  ")
                            .append(instruction.toString()).append(System.lineSeparator());
                    }
                    record.addProperty("assembly", assembly.toString());
                }
                Files.writeString(file, new GsonBuilder().setPrettyPrinting().create().toJson(record)
                    + System.lineSeparator(), StandardCharsets.UTF_8);
                println("EXPORTED " + file + " " + record.get("status"));
            }
        } finally { decompiler.dispose(); }
    }
}
