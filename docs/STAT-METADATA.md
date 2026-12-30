# Curated stat metadata

`Data/poe1/stat_meta.json` and `Data/poe2/stat_meta.json` contain versioned, hand-reviewed metadata for
individual trade stats. The values are **never inferred from stat wording**: each entry is an explicit,
reviewed statement about how that stat should be queried.

## Loading and validation

- `GameData` loads `stat_meta.json` when present; a missing file means no curated metadata (`version = 0`).
  A malformed file throws at startup so data errors surface immediately.
- `scripts/build_app.sh` copies the file into the app bundle next to `stats.json`.
- `tools/check_data.py` validates the schema and runs in CI on every push and pull request.
- Lookup tries the full stat id first (`explicit.stat_3299347043`), then the numeric hash
  (`stat_3299347043`), so one entry can serve the same stat across explicit/implicit/fractured groups.

## Schema

```json
{
  "version": 1,
  "stats": {
    "stat_3299347043": { "better": "higher" }
  }
}
```

| Field | Meaning |
|---|---|
| `better` | `higher`, `lower` or `notComparable`: which roll direction is better for the item owner. |
| `negate` | Reserved: the tooltip value is a penalty and trade expects a negated/inverted form. |
| `tradeId` | Reserved: trade stat id to query instead of the matched one (trade inversion). |
| `decimalPlaces` | Reserved: maximum decimal places for roll values. |
| `rollBounds` | Reserved: `[min, max]` roll bounds for the stat. |

Keys may be full ids or numeric hashes. Do not add entries for option stats (`id|option`) unless the
option-specific behaviour is explicit.

## Current consumption

- `better: lower` makes the trade query use an **upper bound** (`rolled × (1 + margin)`) instead of a
  minimum, unless the user has customized that filter. `better: higher` keeps the default minimum.
- Negative mods keep their existing behaviour; `negate` and `tradeId` are not consumed yet.

## Curation guidelines

1. Add only unambiguous stats (for example plain `increased Damage taken` penalties).
2. PoE 1 and PoE 2 are curated and versioned separately; a shared numeric hash may be reused.
3. Every behavioural change needs a golden query test in `Tests/PoECoreTests/StatMetaTests.swift`.
4. After `scripts/build_app.sh --refresh-data`, review `stat_meta.json` manually: new leagues can add or
   rename stats, and `--refresh-data` does not overwrite the curated file.
5. Bump `version` only when the schema changes, not for routine entry additions.

## Currently curated entries

- PoE 1: `stat_2250533757` (`better: higher`); `stat_3691641145`, `stat_3853018505`, `stat_3743301799`, `stat_2734809852`, `stat_969865219`, `stat_3557561376`, `stat_146268648`, `stat_3616645755`, `stat_4270096386`, `stat_165218607`, `stat_2070361501`, `stat_2156764291`, `stat_705686721`, `stat_1625103793`, `stat_337935900` (`better: lower`).
- PoE 2: `stat_3299347043`, `stat_2250533757` (`better: higher`); `stat_3691641145`, `stat_3923947492`, `stat_4270096386`, `stat_337935900` (`better: lower`).
