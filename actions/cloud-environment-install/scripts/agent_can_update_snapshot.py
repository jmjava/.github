#!/usr/bin/env python3
"""Classify environment.json agentCanUpdateSnapshot per Cursor schema."""
from __future__ import annotations

import argparse
import json
import sys
from typing import Any

SCHEMA_MEANING = "Whether the agent can update the snapshot."


class SnapshotFlagError(ValueError):
    """Present key is not a JSON boolean."""


def classify_flag(data: dict[str, Any]) -> str:
    if "agentCanUpdateSnapshot" not in data:
        return "omitted"
    value = data["agentCanUpdateSnapshot"]
    if not isinstance(value, bool):
        raise SnapshotFlagError(
            f"agentCanUpdateSnapshot must be a JSON boolean; got {type(value).__name__}"
        )
    return "true" if value else "false"


def _load(path: str) -> dict[str, Any]:
    data = json.loads(open(path, encoding="utf-8").read())
    if not isinstance(data, dict):
        raise SnapshotFlagError("environment.json must be an object")
    return data


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=SCHEMA_MEANING)
    parser.add_argument("path", help="path to environment.json")
    args = parser.parse_args(argv)
    try:
        data = _load(args.path)
        status = classify_flag(data)
    except (OSError, json.JSONDecodeError, SnapshotFlagError) as exc:
        print(f"error={exc}", file=sys.stderr)
        return 1
    print(f"status={status}")
    print(f"meaning={SCHEMA_MEANING}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())