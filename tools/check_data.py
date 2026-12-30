#!/usr/bin/env python3
"""Validates the bundled trade data in Data/<game>/.

Checks that base_items.json, items.json and stats.json exist, parse as JSON and
have the shape GameData expects, so a bad --refresh-data download fails in CI
(or locally) instead of at app startup.

Run: python3 tools/check_data.py Data/poe1 Data/poe2
"""
import json
import os
import sys


def load(path, errors):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, json.JSONDecodeError) as e:
        errors.append(f"{path}: {e}")
        return None


def check_base_items(directory, errors):
    path = f"{directory}/base_items.json"
    base = load(path, errors)
    if base is None:
        return
    if not isinstance(base, dict) or not base:
        errors.append(f"{path}: expected a non-empty object of base type -> category")
        return
    for key, value in base.items():
        if not isinstance(key, str) or not key or not isinstance(value, str) or not value:
            errors.append(f"{path}: invalid entry {key!r} -> {value!r}")
            return


def check_groups(directory, name, errors, entry_fields):
    path = f"{directory}/{name}.json"
    doc = load(path, errors)
    if doc is None:
        return
    groups = doc.get("result") if isinstance(doc, dict) else None
    if not isinstance(groups, list) or not groups:
        errors.append(f"{path}: missing non-empty 'result' group list")
        return
    ids = set()
    for group in groups:
        gid = group.get("id") if isinstance(group, dict) else None
        entries = group.get("entries") if isinstance(group, dict) else None
        if not isinstance(gid, str) or not gid or not isinstance(entries, list):
            errors.append(f"{path}: malformed group {gid!r}")
            continue
        ids.add(gid)
        for entry in entries:
            if not isinstance(entry, dict) or any(not isinstance(entry.get(f), str) for f in entry_fields):
                errors.append(f"{path}: malformed entry in group {gid!r}: {entry!r}")
                break
    return ids


def check_stat_meta(directory, errors):
    path = f"{directory}/stat_meta.json"
    if not os.path.exists(path):
        return
    doc = load(path, errors)
    if doc is None:
        return
    if not isinstance(doc.get("version"), int):
        errors.append(f"{path}: missing integer 'version'")
    stats = doc.get("stats")
    if not isinstance(stats, dict):
        errors.append(f"{path}: missing object 'stats'")
        return
    allowed = {"better", "negate", "tradeId", "decimalPlaces", "rollBounds"}
    for key, meta in stats.items():
        if not isinstance(meta, dict) or any(field not in allowed for field in meta):
            errors.append(f"{path}: invalid metadata for {key!r}")
            continue
        if "better" in meta and meta["better"] not in {"higher", "lower", "notComparable"}:
            errors.append(f"{path}: invalid 'better' for {key!r}")
        if "rollBounds" in meta:
            bounds = meta["rollBounds"]
            if not isinstance(bounds, list) or len(bounds) != 2 or not all(isinstance(v, (int, float)) for v in bounds):
                errors.append(f"{path}: invalid 'rollBounds' for {key!r}")


def check_game(directory, errors):
    check_base_items(directory, errors)
    check_groups(directory, "items", errors, ("type",))
    stat_groups = check_groups(directory, "stats", errors, ("id", "text", "type"))
    if stat_groups is not None and "pseudo" not in stat_groups:
        errors.append(f"{directory}/stats.json: missing 'pseudo' group")
    check_stat_meta(directory, errors)


def main():
    errors = []
    directories = sys.argv[1:] or ["Data/poe1", "Data/poe2"]
    for directory in directories:
        check_game(directory, errors)
    if errors:
        print("DATA INVALID:")
        for error in errors:
            print(" -", error)
        sys.exit(1)
    print("Data OK:", ", ".join(directories))


if __name__ == "__main__":
    main()
