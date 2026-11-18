#!/usr/bin/env python3
"""调用 Win11 上的 DSH MCP（通过局域网 192.168.101.9:58457）。

用法:
    python tools/win11_call.py <tool> '<json-args>'
例:
    python tools/win11_call.py dsh_whoami '{}'
    python tools/win11_call.py dsh_run_prompt '{"prompt":"...","cwd":"C:\\\\Users\\\\92428\\\\Desktop\\\\sanguo"}'
"""
import json, sys, urllib.request

URL = "http://192.168.101.9:58457/mcp"
TOKEN = "YNeu8BjPxfX9NVsQmbDmy3OQ6OJ4NYfXqi1j9FI-Pwg"


def rpc(method, params, req_id=1):
    body = json.dumps({"jsonrpc": "2.0", "id": req_id,
                       "method": method, "params": params}).encode()
    req = urllib.request.Request(URL, data=body, headers={
        "Authorization": f"Bearer {TOKEN}",
        "Content-Type": "application/json",
        "Accept": "application/json, text/event-stream",
    })
    with urllib.request.urlopen(req, timeout=600) as r:
        raw = r.read().decode("utf-8", "replace")
    # 兼容 SSE 帧
    if raw.lstrip().startswith("event:") or "\ndata:" in raw:
        for line in raw.splitlines():
            if line.startswith("data:"):
                raw = line[5:].strip()
                break
    return json.loads(raw)


def main():
    if len(sys.argv) < 2:
        print(__doc__); return 1
    tool = sys.argv[1]
    args = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    rpc("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                       "clientInfo": {"name": "mac-driver", "version": "1.0"}}, 1)
    out = rpc("tools/call", {"name": tool, "arguments": args}, 2)
    res = out.get("result", out)
    # 展开 content 数组里的文本
    if isinstance(res, dict) and "content" in res:
        for c in res["content"]:
            if c.get("type") == "text":
                txt = c["text"]
                try:
                    print(json.dumps(json.loads(txt), ensure_ascii=False, indent=2))
                except Exception:
                    print(txt)
    else:
        print(json.dumps(res, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
