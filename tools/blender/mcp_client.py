#!/usr/bin/env python3
"""Tiny JSON-over-TCP client for the Blender MCP add-on (port 9876)."""
import argparse
import json
import socket
import sys


def call(command, host="127.0.0.1", port=9876, timeout=180.0):
    payload = json.dumps(command).encode("utf-8")
    with socket.create_connection((host, port), timeout=timeout) as sock:
        sock.settimeout(timeout)
        sock.sendall(payload)
        chunks = []
        while True:
            data = sock.recv(65536)
            if not data:
                break
            chunks.append(data)
            try:
                return json.loads(b"".join(chunks).decode("utf-8"))
            except (json.JSONDecodeError, UnicodeDecodeError):
                continue
    return json.loads(b"".join(chunks).decode("utf-8"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--code", help="Python code to execute in Blender")
    ap.add_argument("--file", help="Read Python code from a file")
    ap.add_argument("--ping", action="store_true")
    args = ap.parse_args()
    if args.ping:
        command = {"type": "ping"}
    else:
        code = args.code
        if args.file:
            with open(args.file, "r", encoding="utf-8") as fh:
                code = fh.read()
        if not code:
            ap.error("need --code, --file or --ping")
        command = {"type": "execute_code", "params": {"code": code}}
    result = call(command)
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if result.get("status") == "success" else 1


if __name__ == "__main__":
    sys.exit(main())
