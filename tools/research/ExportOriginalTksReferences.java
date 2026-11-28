// Read-only Ghidra post-script: persist global references and bounded instructions.
import com.google.gson.GsonBuilder;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.Instruction;
import ghidra.program.model.symbol.Reference;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

public class ExportOriginalTksReferences extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] args = getScriptArgs();
        if (args.length < 2) throw new IllegalArgumentException(
            "Usage: ExportOriginalTksReferences.java <new-output-file> <address> [...]");
        Path file = Path.of(args[0]);
        if (Files.exists(file)) throw new IllegalStateException("Refusing overwrite: " + file);
        JsonObject record = new JsonObject();
        record.addProperty("provider", "Ghidra headless 12.1.4");
        record.addProperty("operation", "global_references_with_instruction_context");
        record.addProperty("target_sha256", currentProgram.getExecutableSHA256());
        record.addProperty("target_name", currentProgram.getName());
        JsonArray targets = new JsonArray();
        for (int i = 1; i < args.length; i++) {
            Address address = toAddr(args[i]);
            JsonObject target = new JsonObject();
            target.addProperty("address", "0x" + address.toString());
            JsonArray references = new JsonArray();
            for (Reference reference : getReferencesTo(address)) {
                JsonObject entry = new JsonObject();
                Address from = reference.getFromAddress();
                entry.addProperty("from", "0x" + from.toString());
                entry.addProperty("type", reference.getReferenceType().toString());
                Function function = getFunctionContaining(from);
                if (function != null) entry.addProperty("function_entry",
                    "0x" + function.getEntryPoint().toString());
                StringBuilder context = new StringBuilder();
                Instruction instruction = getInstructionAt(from);
                if (instruction != null) {
                    for (int j = 0; j < 5 && instruction.getPrevious() != null; j++)
                        instruction = instruction.getPrevious();
                    for (int j = 0; j < 14 && instruction != null; j++) {
                        context.append(instruction.getAddress()).append("  ")
                            .append(instruction.toString()).append(System.lineSeparator());
                        instruction = instruction.getNext();
                    }
                }
                entry.addProperty("instruction_context", context.toString());
                references.add(entry);
            }
            target.add("references", references);
            targets.add(target);
        }
        record.add("targets", targets);
        Files.writeString(file, new GsonBuilder().setPrettyPrinting().create().toJson(record)
            + System.lineSeparator(), StandardCharsets.UTF_8);
        println("EXPORTED " + file);
    }
}
