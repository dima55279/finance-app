#!/usr/bin/env python3
"""Render a Secret from the two required values in the Compose .env file."""
import base64
import json
import re
from pathlib import Path

def main():
    values = {}
    for line in Path(".env").read_text().splitlines():
        key, _, value = line.partition("=")
        if key in {"POSTGRES_PASSWORD", "JWT_SECRET"}:
            if key in values or not re.fullmatch(r"[a-fA-F0-9]{32,128}", value):
                raise SystemExit(f"Invalid or duplicate {key}; use scripts/init-env.sh for a fresh lab.")
            values[key] = base64.b64encode(value.encode()).decode()
    if len(values) != 2:
        raise SystemExit("Missing POSTGRES_PASSWORD or JWT_SECRET in .env")
    print(json.dumps({
        "apiVersion": "v1", "kind": "Secret",
        "metadata": {"namespace": "finance", "name": "finance-secrets"},
        "type": "Opaque", "data": values,
    }))


if __name__ == "__main__":
    main()
