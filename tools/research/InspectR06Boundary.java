import ghidra.app.script.GhidraScript;
import ghidra.program.model.address.*;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.*;

public class InspectR06Boundary extends GhidraScript {
    @Override
    public void run() throws Exception {
        Address start = toAddr("0x43b7fc");
        Address end = toAddr("0x43bf1f");
        AddressSetView region = new AddressSet(start, end);
        FunctionManager functions = currentProgram.getFunctionManager();

        println("BOUNDARY " + start + ".." + end);
        FunctionIterator functionIterator = functions.getFunctions(true);
        while (functionIterator.hasNext()) {
            Function function = functionIterator.next();
            if (region.contains(function.getEntryPoint()) || function.getBody().intersects(region)) {
                println("FUNCTION " + function.getEntryPoint() + " " + function.getName()
                    + " body=" + function.getBody());
            }
        }

        Listing listing = currentProgram.getListing();
        InstructionIterator instructions = listing.getInstructions(region, true);
        while (instructions.hasNext()) {
            Instruction instruction = instructions.next();
            println("INSTRUCTION " + instruction.getAddress() + " " + instruction);
        }

        ReferenceManager references = currentProgram.getReferenceManager();
        AddressIterator sources = references.getReferenceSourceIterator(currentProgram.getMemory(), true);
        while (sources.hasNext()) {
            Address source = sources.next();
            for (Reference reference : references.getReferencesFrom(source)) {
                if (region.contains(reference.getToAddress()) && !region.contains(source)) {
                    println("INCOMING " + source + " -> " + reference.getToAddress()
                        + " " + reference.getReferenceType());
                }
            }
        }
    }
}
