#!/usr/bin/env node
// One MCP tool call through the user's stdio bridge; no credentials are read.
import { spawn } from "node:child_process";
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { createInterface } from "node:readline";

const input = JSON.parse(readFileSync(process.argv[2] ?? 0, "utf8"));
const bridge = join(homedir(), ".dsh/profiles/desktop/node_modules/dsh-mcp-btwy/bin/dsh-mcp-stdio.mjs");
const child = spawn(process.execPath, [bridge], {
  env: { ...process.env, DSH_MCP_CLIENT: "codex-sanguo" },
  stdio: ["pipe", "pipe", "inherit"],
});
const pending = new Map();
let sequence = 0;
const lines = createInterface({ input: child.stdout });
lines.on("line", (line) => {
  try {
    const message = JSON.parse(line);
    const waiter = pending.get(message.id);
    if (waiter) {
      pending.delete(message.id);
      waiter.resolve(message);
    }
  } catch (error) {
    process.stderr.write(`Invalid MCP response: ${error.message}\n`);
  }
});
child.on("exit", () => {
  for (const waiter of pending.values()) waiter.reject(new Error("stdio bridge exited"));
  pending.clear();
});
function request(method, params) {
  return new Promise((resolve, reject) => {
    const id = ++sequence;
    pending.set(id, { resolve, reject });
    child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", id, method, params })}\n`);
  });
}
const ceiling = Math.min(60000, Math.max(5000, (input.args?.timeoutMs ?? 25000) + 10000));
const timeout = setTimeout(() => {
  process.stderr.write("MCP call timed out; check DSH state before retrying a mutation.\n");
  child.kill();
  process.exitCode = 1;
}, ceiling);
try {
  const initialized = await request("initialize", {
    protocolVersion: "2025-03-26", capabilities: {},
    clientInfo: { name: "codex-sanguo", version: "1" },
  });
  if (initialized.error) throw new Error(JSON.stringify(initialized.error));
  child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" })}\n`);
  const response = await request("tools/call", { name: input.tool, arguments: input.args ?? {} });
  if (response.error) throw new Error(JSON.stringify(response.error));
  console.log(JSON.stringify(response.result.structuredContent ?? response.result, null, 2));
  if (response.result.isError) process.exitCode = 1;
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
} finally {
  clearTimeout(timeout);
  child.stdin.end();
}
