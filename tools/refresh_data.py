#!/usr/bin/env python3
"""Refreshes trade data additively for both games.

Downloads the current trade stats/items and RePoE base items, then:
- replaces Data/<game>/items.json with the fresh trade snapshot;
- merges new stat templates into Data/<game>/stats.json without removing existing ones;
- regenerates base types and merges them without removing existing entries;
- trims PoE 1 league-mechanic stat groups, as scripts/build_app.sh did before.

Existing entries are preserved so fixtures and parser tests are not invalidated by a data refresh.
Run from the repository root: python3 -I tools/refresh_data.py
"""
import json
import re
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from gen_base_items import build_base_items
from trim_stats import DROP as POE1_DROP_GROUPS
import check_data

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "Data"
UA = "PoEPriceCheck/0.1 (macOS; personal OCR price-check overlay; data refresh)"
TRADE = {
    "poe1": "https://www.pathofexile.com/api/trade",
    "poe2": "https://www.pathofexile.com/api/trade2",
}
REPOE = {
    "poe1": "https://repoe-fork.github.io/base_items.min.json",
    "poe2": "https://repoe-fork.github.io/poe2/base_items.min.json",
}
NUMBER = re.compile(r"[+\-]?\d+(?:[.,]\d+)?")


def download_text(url):
    result = subprocess.run(["curl", "-fsS", "--max-time", "60", "-A", UA, url],
                            capture_output=True, text=True)
    if result.returncode != 0:
        raise RuntimeError(f"download failed: {url}: {result.stderr.strip()}")
    return result.stdout


def download(url):
    return json.loads(download_text(url))


def load(path):
    if not path.exists():
        return None
    return json.loads(path.read_text(encoding="utf-8"))


def save(path, document, pretty=False):
    if pretty:
        text = json.dumps(document, indent=0, ensure_ascii=False)
    else:
        text = json.dumps(document, separators=(",", ":"), ensure_ascii=False)
    path.write_text(text, encoding="utf-8")


def norm(text):
    return NUMBER.sub("#", text).lower()


def merge_stats(existing, fresh):
    groups = {group["id"]: group for group in existing["result"]}
    order = [group["id"] for group in existing["result"]]
    keys = {(group["id"], norm(entry["text"])) for group in existing["result"] for entry in group["entries"]}
    added = 0
    for fresh_group in fresh["result"]:
        gid = fresh_group["id"]
        if gid not in groups:
            groups[gid] = {"id": gid, "label": fresh_group.get("label", gid), "entries": []}
            order.append(gid)
        for entry in fresh_group["entries"]:
            key = (gid, norm(entry["text"]))
            if key in keys:
                continue
            keys.add(key)
            groups[gid]["entries"].append(entry)
            added += 1
    return {"result": [groups[gid] for gid in order]}, added


def main():
    for game in ("poe1", "poe2"):
        directory = DATA / game
        directory.mkdir(parents=True, exist_ok=True)

        items_text = download_text(f"{TRADE[game]}/data/items")
        items = json.loads(items_text)
        (directory / "items.json").write_text(items_text, encoding="utf-8")
        trade_types = {entry["type"] for group in items["result"] for entry in group["entries"]}

        fresh_stats = download(f"{TRADE[game]}/data/stats")
        existing_stats = load(directory / "stats.json") or {"result": []}
        merged_stats, added = merge_stats(existing_stats, fresh_stats)
        if game == "poe1":
            merged_stats["result"] = [group for group in merged_stats["result"] if group["id"] not in POE1_DROP_GROUPS]
        save(directory / "stats.json", merged_stats)

        repoe = download(REPOE[game])
        generated = build_base_items(repoe, trade_types, game)
        existing_base = load(directory / "base_items.json") or {}
        merged_base = dict(existing_base)
        for name, category in generated.items():
            merged_base.setdefault(name, category)
        save(directory / "base_items.json", dict(sorted(merged_base.items())), pretty=True)

        print(f"{game}: items={len(trade_types)} stats +{added} base={len(merged_base)}")

    errors = []
    for game in ("poe1", "poe2"):
        check_data.check_game(str(DATA / game), errors)
    if errors:
        print("DATA INVALID:")
        for error in errors:
            print(" -", error)
        sys.exit(1)
    print("Data refresh complete and valid")


if __name__ == "__main__":
    main()
