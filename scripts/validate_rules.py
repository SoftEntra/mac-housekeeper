#!/usr/bin/env python3
"""Validate every rule YAML file against Sources/CleanerKit/Rules/schema.json.

Usage: python3 scripts/validate_rules.py   (requires: pip install pyyaml jsonschema)
"""
import json
import pathlib
import sys

import jsonschema
import yaml

ROOT = pathlib.Path(__file__).resolve().parent.parent / "Sources" / "CleanerKit" / "Rules"
SCHEMA = json.loads((ROOT / "schema.json").read_text())
RULE_FOLDERS = ["junk", "browsers"]


def main() -> int:
    # Validate each rule on its own so errors point at the exact rule and field.
    rule_schema = {"$schema": SCHEMA["$schema"], "$defs": SCHEMA["$defs"], "$ref": "#/$defs/rule"}
    validator = jsonschema.Draft202012Validator(rule_schema)
    errors, seen, count = 0, {}, 0
    for folder in RULE_FOLDERS:
        for path in sorted((ROOT / folder).glob("*.y*ml")):
            data = yaml.safe_load(path.read_text())
            for rule in data if isinstance(data, list) else [data]:
                count += 1
                for error in validator.iter_errors(rule):
                    errors += 1
                    location = "/".join(str(p) for p in error.absolute_path) or "(rule)"
                    print(f"{path.relative_to(ROOT)}: {rule.get('id', '?')}: {location}: {error.message}")
                rule_id = rule.get("id")
                if rule_id in seen:
                    errors += 1
                    print(f"{path.relative_to(ROOT)}: duplicate id {rule_id!r} (also in {seen[rule_id]})")
                seen[rule_id] = path.relative_to(ROOT)
                if rule.get("action") == "delete" and rule.get("safety", "review") == "safe":
                    errors += 1
                    print(f"{path.relative_to(ROOT)}: {rule_id}: permanent-delete rules must not be 'safe'")
    print(f"{count} rules checked, {errors} problem(s).")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
