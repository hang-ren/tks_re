// Export an existing Program without analysis, target execution, or database edits.
import com.google.gson.*;
import ghidra.app.decompiler.*;
import ghidra.app.script.GhidraScript;
import ghidra.framework.Application;
import ghidra.program.model.address.*;
import ghidra.program.model.data.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.mem.MemoryBlock;
import ghidra.program.model.symbol.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.*;

public class ExportOriginalTksCorpus extends GhidraScript {
    private final Gson gson = new GsonBuilder().setPrettyPrinting().create();
    private final Gson compact = new Gson();
    private final Map<DataType, String> typeHashes = new IdentityHashMap<>();
    private final Map<String, List<Path>> legacy = new HashMap<>();
    private final Set<String> refresh = new HashSet<>();
    private Path output;
    private String targetHash;
    private int timeout = 30;
    private Path artifact;
    private static final int SCHEMA = 1;

    private String address(Address a) {
        if (a == null) return null;
        String value = "0x" + Long.toUnsignedString(a.getOffset(), 16);
        return a.getAddressSpace().equals(currentProgram.getAddressFactory()
            .getDefaultAddressSpace()) ? value : a.getAddressSpace().getName() + ":" + value;
    }

    private String hash(byte[] bytes) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
    }

    private String hash(String text) throws Exception {
        return hash(text.getBytes(StandardCharsets.UTF_8));
    }

    private void write(Path path, JsonElement value) throws Exception {
        Files.createDirectories(path.getParent());
        Path temporary = path.resolveSibling(path.getFileName() + ".partial");
        Files.writeString(temporary, gson.toJson(value) + "\n", StandardCharsets.UTF_8);
        Files.move(temporary, path, StandardCopyOption.REPLACE_EXISTING,
            StandardCopyOption.ATOMIC_MOVE);
    }

    private void mirror(Path path, String text) throws Exception {
        if (Files.exists(path) && Files.readString(path).equals(text)) return;
        Path temporary = path.resolveSibling(path.getFileName() + ".partial");
        Files.writeString(temporary, text, StandardCharsets.UTF_8);
        Files.move(temporary, path, StandardCopyOption.REPLACE_EXISTING,
            StandardCopyOption.ATOMIC_MOVE);
    }

    private JsonObject read(Path path) throws Exception {
        return JsonParser.parseString(Files.readString(path)).getAsJsonObject();
    }

    private String value(JsonObject object, String key) {
        return object.has(key) && !object.get(key).isJsonNull()
            ? object.get(key).getAsString() : "";
    }

    private void typeDefinition(DataType type, Set<DataType> visited, StringBuilder text) {
        if (type == null) return;
        text.append(type.getClass().getName()).append("|").append(type.getPathName())
            .append("|").append(type.getLength()).append("|").append(type).append("\n");
        if (!visited.add(type)) return;
        if (type instanceof Composite composite) {
            for (DataTypeComponent component : composite.getDefinedComponents()) {
                text.append(component.getOffset()).append("|").append(component.getLength())
                    .append("|").append(component.getFieldName()).append("|")
                    .append(component.getComment()).append("\n");
                typeDefinition(component.getDataType(), visited, text);
            }
        } else if (type instanceof Pointer pointer) {
            typeDefinition(pointer.getDataType(), visited, text);
        } else if (type instanceof Array array) {
            text.append(array.getNumElements()).append("\n");
            typeDefinition(array.getDataType(), visited, text);
        } else if (type instanceof TypeDef alias) {
            typeDefinition(alias.getBaseDataType(), visited, text);
        } else if (type instanceof FunctionDefinition definition) {
            text.append(definition.getPrototypeString(true)).append("\n");
            typeDefinition(definition.getReturnType(), visited, text);
            for (ParameterDefinition parameter : definition.getArguments())
                typeDefinition(parameter.getDataType(), visited, text);
        } else if (type instanceof ghidra.program.model.data.Enum enumeration) {
            for (String name : enumeration.getNames())
                text.append(name).append("=").append(enumeration.getValue(name)).append("\n");
        }
    }

    private String typeHash(DataType type) throws Exception {
        if (type == null) return "";
        if (!typeHashes.containsKey(type)) {
            StringBuilder text = new StringBuilder();
            typeDefinition(type, Collections.newSetFromMap(new IdentityHashMap<>()), text);
            typeHashes.put(type, hash(text.toString()));
        }
        return typeHashes.get(type);
    }

    private String signature(Function f) throws Exception {
        StringBuilder text = new StringBuilder(f.getPrototypeString(false, true));
        text.append("|").append(f.hasVarArgs()).append("|").append(f.hasNoReturn())
            .append("|").append(f.getStackPurgeSize()).append("|")
            .append(typeHash(f.getReturnType()));
        for (Variable variable : f.getAllVariables())
            text.append("\n").append(variable.getName()).append("|")
                .append(variable.getVariableStorage()).append("|")
                .append(variable.getFirstUseOffset()).append("|")
                .append(typeHash(variable.getDataType()));
        return text.toString();
    }

    private JsonArray ranges(AddressSetView body) {
        JsonArray ranges = new JsonArray();
        for (AddressRange range : body) {
            JsonObject row = new JsonObject();
            row.addProperty("start", address(range.getMinAddress()));
            row.addProperty("end_inclusive", address(range.getMaxAddress()));
            ranges.add(row);
        }
        return ranges;
    }

    private JsonObject metadata(Function f) throws Exception {
        JsonObject row = new JsonObject();
        row.addProperty("entry", address(f.getEntryPoint()));
        row.addProperty("name", f.getName(true));
        row.addProperty("external", f.isExternal());
        row.addProperty("thunk", f.isThunk());
        row.addProperty("prototype", f.getPrototypeString(false, true));
        row.addProperty("signature_source", f.getSignatureSource().toString());
        row.addProperty("signature_types_sha256", hash(signature(f)));
        row.add("body_ranges", ranges(f.getBody()));
        row.addProperty("body_size", f.getBody().getNumAddresses());
        Function thunk = f.getThunkedFunction(false);
        if (thunk != null) row.addProperty("thunk_target", address(thunk.getEntryPoint()));
        return row;
    }

    private String assembly(Function f) {
        StringBuilder text = new StringBuilder();
        for (Instruction instruction : currentProgram.getListing()
                .getInstructions(f.getBody(), true))
            text.append(instruction.getAddress()).append("  ").append(instruction).append("\n");
        return text.toString();
    }

    private String fingerprint(Function f, JsonObject metadata, String asm) throws Exception {
        StringBuilder text = new StringBuilder(compact.toJson(metadata)).append(asm)
            .append("|").append(Application.getApplicationVersion()).append("|decompile");
        for (AddressRange range : f.getBody()) {
            byte[] bytes = new byte[(int) range.getLength()];
            int count = currentProgram.getMemory().getBytes(range.getMinAddress(), bytes);
            if (count != bytes.length) throw new IOException("Incomplete body read: " + range);
            text.append(hash(bytes));
        }
        SortedSet<String> dependencies = new TreeSet<>();
        AddressIterator sources = currentProgram.getReferenceManager()
            .getReferenceSourceIterator(f.getBody(), true);
        while (sources.hasNext()) {
            for (Reference reference : currentProgram.getReferenceManager()
                    .getReferencesFrom(sources.next())) {
                Address to = reference.getToAddress();
                Function callee = getFunctionAt(to);
                Data data = currentProgram.getListing().getDataContaining(to);
                Symbol symbol = currentProgram.getSymbolTable().getPrimarySymbol(to);
                dependencies.add(address(to) + "|" + reference.getReferenceType() + "|"
                    + (callee == null ? "" : signature(callee)) + "|"
                    + (data == null ? "" : typeHash(data.getDataType())) + "|"
                    + (symbol == null ? "" : symbol.getName(true)));
            }
        }
        text.append(dependencies);
        return hash(text.toString());
    }

    private void addLegacy(Path directory) throws Exception {
        if (!Files.isDirectory(directory)) return;
        try (var paths = Files.walk(directory)) {
            for (Path path : paths.filter(p -> p.toString().endsWith(".json")).sorted().toList()) {
                JsonObject record;
                try { record = read(path); } catch (Exception ignored) { continue; }
                if (targetHash.equals(value(record, "target_sha256"))
                        && "complete".equals(value(record, "status"))
                        && record.has("pseudocode") && record.has("assembly")
                        && record.has("function_entry")) {
                    String entry = address(toAddr(value(record, "function_entry")));
                    legacy.computeIfAbsent(entry, key -> new ArrayList<>()).add(path);
                }
            }
        }
    }

    private JsonObject legacyResult(String entry, String asm) throws Exception {
        for (Path path : legacy.getOrDefault(entry, List.of())) {
            JsonObject old = read(path);
            if (value(old, "assembly").replace("\r\n", "\n").trim().equals(asm.trim())
                    && !value(old, "pseudocode").isBlank()) {
                JsonObject result = new JsonObject();
                result.addProperty("status", "complete");
                result.addProperty("pseudocode", value(old, "pseudocode"));
                result.addProperty("diagnostic", value(old, "diagnostic"));
                result.addProperty("reused_from", path.toString());
                result.addProperty("reused_record_sha256", hash(Files.readAllBytes(path)));
                result.addProperty("reuse_limit",
                    "Legacy record has no type fingerprint; SHA, entry and full assembly matched. "
                    + "Current metadata fingerprint was captured at migration, not at old decompilation.");
                return result;
            }
        }
        return null;
    }

    private long exportReferences() throws Exception {
        Path file = output.resolve("references.jsonl.partial");
        long count = 0;
        try (BufferedWriter writer = Files.newBufferedWriter(file, StandardCharsets.UTF_8)) {
            AddressIterator sources = currentProgram.getReferenceManager()
                .getReferenceSourceIterator(currentProgram.getMemory(), true);
            while (sources.hasNext()) {
                monitor.checkCancelled();
                for (Reference reference : currentProgram.getReferenceManager()
                        .getReferencesFrom(sources.next())) {
                    JsonObject row = new JsonObject();
                    Address from = reference.getFromAddress(), to = reference.getToAddress();
                    row.addProperty("from", address(from));
                    row.addProperty("to", address(to));
                    row.addProperty("kind", reference.getReferenceType().toString());
                    row.addProperty("call", reference.getReferenceType().isCall());
                    row.addProperty("read", reference.getReferenceType().isRead());
                    row.addProperty("write", reference.getReferenceType().isWrite());
                    row.addProperty("operand", reference.getOperandIndex());
                    Function source = getFunctionContaining(from);
                    Function target = getFunctionAt(to);
                    if (target == null) target = getFunctionContaining(to);
                    if (source != null) row.addProperty("source_entry", address(source.getEntryPoint()));
                    if (target != null) row.addProperty("target_entry", address(target.getEntryPoint()));
                    writer.write(compact.toJson(row)); writer.newLine(); count++;
                }
            }
        }
        Files.move(file, output.resolve("references.jsonl"), StandardCopyOption.REPLACE_EXISTING,
            StandardCopyOption.ATOMIC_MOVE);
        return count;
    }

    private long exportComputedFlows() throws Exception {
        Path file = output.resolve("computed_flows.jsonl.partial");
        long count = 0;
        try (BufferedWriter writer = Files.newBufferedWriter(file, StandardCharsets.UTF_8)) {
            for (Instruction instruction : currentProgram.getListing().getInstructions(true)) {
                monitor.checkCancelled();
                if (!instruction.getFlowType().isComputed()) continue;
                JsonObject row = new JsonObject();
                row.addProperty("address", address(instruction.getAddress()));
                row.addProperty("assembly", instruction.toString());
                row.addProperty("call", instruction.getFlowType().isCall());
                Function f = getFunctionContaining(instruction.getAddress());
                if (f != null) row.addProperty("source_entry", address(f.getEntryPoint()));
                JsonArray flows = new JsonArray();
                for (Address flow : instruction.getFlows()) flows.add(address(flow));
                row.add("known_flows", flows);
                writer.write(compact.toJson(row)); writer.newLine(); count++;
            }
        }
        Files.move(file, output.resolve("computed_flows.jsonl"),
            StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
        return count;
    }

    private void event(String entry, String status) throws Exception {
        JsonObject event = new JsonObject();
        event.addProperty("at", Instant.now().toString());
        event.addProperty("entry", entry); event.addProperty("status", status);
        Files.writeString(output.resolve("attempts.jsonl"), compact.toJson(event) + "\n",
            StandardCharsets.UTF_8, StandardOpenOption.CREATE, StandardOpenOption.APPEND);
    }

    @Override
    public void run() throws Exception {
        String[] args = getScriptArgs();
        if (args.length < 2) throw new IllegalArgumentException(
            "Usage: ExportOriginalTksCorpus.java <output> <expected-sha256> "
            + "[legacy=<directory>] [refresh=<entry,...>] [timeout=<seconds>] [artifact=<file>]");
        output = Path.of(args[0]).toAbsolutePath();
        targetHash = currentProgram.getExecutableSHA256();
        if (!targetHash.equals(args[1])) throw new IllegalArgumentException("Target SHA mismatch");
        Files.createDirectories(output.resolve("functions"));
        if (Files.exists(output.resolve("manifest.json"))
                && !targetHash.equals(value(read(output.resolve("manifest.json")), "target_sha256")))
            throw new IllegalArgumentException("Corpus identity mismatch");
        for (int i = 2; i < args.length; i++) {
            if (args[i].startsWith("legacy=")) addLegacy(Path.of(args[i].substring(7)));
            else if (args[i].startsWith("refresh="))
                for (String entry : args[i].substring(8).split(","))
                    refresh.add(address(toAddr(entry)));
            else if (args[i].startsWith("timeout="))
                timeout = Integer.parseInt(args[i].substring(8));
            else if (args[i].startsWith("artifact="))
                artifact = Path.of(args[i].substring(9)).toAbsolutePath();
            else throw new IllegalArgumentException("Unknown argument: " + args[i]);
        }
        if (timeout <= 0) throw new IllegalArgumentException("Timeout must be positive");
        List<Function> functions = new ArrayList<>();
        for (Function f : currentProgram.getFunctionManager().getFunctions(true)) functions.add(f);
        for (String entry : refresh)
            if (getFunctionAt(toAddr(entry)) == null)
                throw new IllegalArgumentException("Refresh requires an exact function entry: " + entry);
        JsonObject manifest = new JsonObject();
        manifest.addProperty("schema", SCHEMA);
        manifest.addProperty("target_name", currentProgram.getName());
        manifest.addProperty("target_sha256", targetHash);
        manifest.addProperty("ghidra_version", Application.getApplicationVersion());
        manifest.addProperty("original_executable_path", currentProgram.getExecutablePath());
        if (artifact != null) {
            if (!targetHash.equals(hash(Files.readAllBytes(artifact))))
                throw new IllegalArgumentException("Workspace artifact SHA mismatch: " + artifact);
            manifest.addProperty("workspace_artifact_path", artifact.toString());
        }
        manifest.addProperty("image_base", address(currentProgram.getImageBase()));
        manifest.addProperty("started_at", Instant.now().toString());
        manifest.addProperty("state", "running");
        manifest.addProperty("timeout_seconds", timeout);
        manifest.addProperty("counter_scope",
            "processed/cached/reused_legacy/decompiled count this invocation only; "
            + "stored_legacy_records counts persistent provenance.");
        manifest.addProperty("internal_count", functions.size());
        manifest.addProperty("function_manager_count", currentProgram.getFunctionManager().getFunctionCount());
        AddressSet bodies = new AddressSet(), executable = new AddressSet();
        for (Function f : functions) bodies.add(f.getBody());
        JsonArray blocks = new JsonArray();
        for (MemoryBlock block : currentProgram.getMemory().getBlocks()) {
            JsonObject row = new JsonObject();
            row.addProperty("name", block.getName());
            row.addProperty("start", address(block.getStart()));
            row.addProperty("end_inclusive", address(block.getEnd()));
            row.addProperty("size", block.getSize());
            row.addProperty("execute", block.isExecute());
            row.addProperty("initialized", block.isInitialized());
            blocks.add(row);
            if (block.isExecute()) executable.add(block.getStart(), block.getEnd());
        }
        manifest.add("memory_blocks", blocks);
        manifest.addProperty("function_body_union_bytes", bodies.getNumAddresses());
        manifest.addProperty("executable_bytes", executable.getNumAddresses());
        AddressSet uncovered = executable.subtract(bodies);
        manifest.addProperty("executable_bytes_outside_functions", uncovered.getNumAddresses());
        write(output.resolve("uncovered_executable_ranges.json"), ranges(uncovered));
        manifest.addProperty("scope", "Recognized functions and known static references; indirect targets "
            + "and unidentified code remain incomplete. No target execution or auto-analysis.");
        JsonArray externals = new JsonArray();
        for (Function f : currentProgram.getFunctionManager().getExternalFunctions())
            externals.add(metadata(f));
        write(output.resolve("externals.json"), externals);
        manifest.addProperty("external_count", externals.size());
        write(output.resolve("manifest.json"), manifest);
        manifest.addProperty("reference_count", exportReferences());
        manifest.addProperty("computed_flow_count", exportComputedFlows());
        JsonArray inventory = new JsonArray();
        for (Function f : functions) {
            JsonObject row = metadata(f);
            row.addProperty("status", "pending");
            inventory.add(row);
        }
        write(output.resolve("inventory.json"), inventory);
        DecompInterface decompiler = new DecompInterface();
        int reused = 0, decompiled = 0, cached = 0, storedLegacy = 0;
        try {
            if (!decompiler.openProgram(currentProgram))
                throw new IllegalStateException(decompiler.getLastMessage());
            for (int i = 0; i < functions.size(); i++) {
                monitor.checkCancelled();
                Function f = functions.get(i);
                JsonObject row = inventory.get(i).getAsJsonObject();
                String entry = address(f.getEntryPoint()), asm = assembly(f);
                String fingerprint = fingerprint(f, metadata(f), asm);
                row.addProperty("fingerprint", fingerprint);
                String stem = String.format("%08x", f.getEntryPoint().getOffset());
                Path file = output.resolve("functions/" + stem + ".json");
                row.addProperty("file", "functions/" + stem + ".json");
                JsonObject result = Files.exists(file) ? read(file) : null;
                if (result != null && (!targetHash.equals(value(result, "target_sha256"))
                        || !entry.equals(value(result, "function_entry"))))
                    throw new IllegalStateException("Cached function identity mismatch: " + file);
                if (result != null && !refresh.contains(entry)) {
                    row.addProperty("status", fingerprint.equals(value(result, "fingerprint"))
                        ? value(result, "status") : "stale");
                    row.addProperty("cached_fingerprint", value(result, "fingerprint"));
                    cached++;
                } else {
                    if (result != null) {
                        Path history = output.resolve("history/" + stem + "/"
                            + Instant.now().toEpochMilli() + "-" + UUID.randomUUID() + ".json");
                        Files.createDirectories(history.getParent());
                        Files.copy(file, history);
                    }
                    event(entry, "started");
                    result = refresh.contains(entry) ? null : legacyResult(entry, asm);
                    if (result != null) reused++;
                    else {
                        result = new JsonObject();
                        long start = System.nanoTime();
                        try {
                            monitor.checkCancelled();
                            DecompileResults decoded = decompiler.decompileFunction(f, timeout, monitor);
                            monitor.checkCancelled();
                            boolean complete = decoded.decompileCompleted()
                                && decoded.getDecompiledFunction() != null;
                            result.addProperty("status", decoded.isTimedOut() ? "timeout"
                                : complete ? "complete" : "failed");
                            result.addProperty("diagnostic", decoded.getErrorMessage());
                            if (complete) result.addProperty("pseudocode",
                                decoded.getDecompiledFunction().getC());
                        } catch (ghidra.util.exception.CancelledException exception) {
                            throw exception;
                        } catch (Exception exception) {
                            result.addProperty("status", "exception");
                            result.addProperty("diagnostic", exception.toString());
                        }
                        result.addProperty("elapsed_ms", (System.nanoTime() - start) / 1000000);
                        decompiled++;
                    }
                    result.addProperty("schema", SCHEMA);
                    result.addProperty("target_sha256", targetHash);
                    result.addProperty("target_name", currentProgram.getName());
                    result.addProperty("function_entry", entry);
                    result.addProperty("function_name", f.getName(true));
                    result.addProperty("fingerprint", fingerprint);
                    result.addProperty("exported_at", Instant.now().toString());
                    result.addProperty("assembly", asm);
                    result.add("metadata", metadata(f));
                    write(file, result);
                    row.addProperty("status", value(result, "status"));
                    event(entry, value(result, "status"));
                }
                // JSON is canonical; a resumed run repairs interrupted text mirrors without decompiling.
                mirror(output.resolve("functions/" + stem + ".asm"), value(result, "assembly"));
                Path pseudo = output.resolve("functions/" + stem + ".c");
                if (result.has("pseudocode")) mirror(pseudo, value(result, "pseudocode"));
                else Files.deleteIfExists(pseudo);
                if (result.has("reused_from")) storedLegacy++;
                if (i % 25 == 0 || i + 1 == functions.size()) {
                    manifest.addProperty("processed", i + 1);
                    manifest.addProperty("cached", cached);
                    manifest.addProperty("reused_legacy", reused);
                    manifest.addProperty("decompiled", decompiled);
                    manifest.addProperty("stored_legacy_records", storedLegacy);
                    write(output.resolve("inventory.json"), inventory);
                    write(output.resolve("manifest.json"), manifest);
                    println("CORPUS " + (i + 1) + "/" + functions.size()
                        + " cached=" + cached + " legacy=" + reused + " decompiled=" + decompiled);
                }
            }
            JsonObject counts = new JsonObject();
            for (JsonElement element : inventory) {
                String status = value(element.getAsJsonObject(), "status");
                counts.addProperty(status, counts.has(status) ? counts.get(status).getAsInt() + 1 : 1);
            }
            manifest.add("status_counts", counts);
            manifest.addProperty("state", "completed");
            manifest.addProperty("finished_at", Instant.now().toString());
            write(output.resolve("manifest.json"), manifest);
            println("CORPUS COMPLETE " + compact.toJson(counts));
        } finally {
            decompiler.dispose();
        }
    }
}
