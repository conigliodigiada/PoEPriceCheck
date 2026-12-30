# EE2 compatibility plan for macOS + GeForce NOW

## Objective

Make the standalone Swift app the reference price-checking tool for the current infrastructure:

- macOS 14+ on Apple Silicon;
- Path of Exile 1 and Path of Exile 2 tooltips rendered by GeForce NOW;
- English tooltips;
- read-only screen capture and public poe.ninja/trade APIs.

The target is functional parity for the features that can be obtained from the visible tooltip and public APIs. It is not a port of the Windows clipboard bridge and not a claim that OCR can recover information that is not visible.

## Architecture

```text
ScreenCaptureKit
  -> Vision OCR + colour/geometry classification
  -> tooltip line blocks
  -> advanced modifier metadata groups
  -> stat matcher + roll model
  -> rare/unique/item filters
  -> official trade query + poe.ninja pricing
  -> editable SwiftUI panel
```

The parser must retain information instead of discarding it early:

- raw OCR lines and their colours;
- modifier kind and generation;
- modifier name, tier, rank, tags and roll increment;
- actual roll, roll bounds, decimal precision and unscalable/option values;
- unknown modifiers for review;
- item requirements, properties and flags.

## Phase 1 — Stable parser and query core (first implementation increment)

- Consume item flags such as `Fractured` and `Veiled` without also reporting them as unknown modifiers.
- Preserve advanced `{ ... }` metadata: name, tier, rank, tags and roll increment.
- Apply roll increments to query values with EE2-compatible truncation and skip unscalable rolls.
- Keep existing multi-line joining and unknown-modifier preservation.
- Add regression tests for flags, advanced metadata and roll increments.

## Phase 2 — Metadata-driven stat and roll semantics

The current official stats files contain IDs and templates, but not all of the information needed to reproduce EE2 roll behaviour. Add a reviewed, versioned metadata pipeline for:

- `better` (positive roll, negative roll, not comparable);
- matcher negation and option values;
- trade inversion;
- decimal precision and roll bounds;
- stat-group resolution by modifier type, category and item variant.

Do not infer these fields from wording alone. PoE 1 and PoE 2 metadata must be versioned and tested separately. Any import or reuse of reference data requires an explicit licence/source review; the implementation must remain standalone and must not depend on another repository at runtime.

Verification:

- positive and negative rolls;
- `increased`/`reduced` and `more`/`less` pairs;
- dedicated negative stat IDs and inverted trade IDs;
- option stats and unscalable values;
- decimal and multi-value rolls;
- golden queries compared with EE2 fixtures.

## Phase 3 — EE2 filter coverage

Implement filters in dependency order:

1. Exact and relaxed stat searches with stable per-stat editors.
2. Pseudo totals, local properties, DPS and resistances.
3. Item filters supported by visible data: item level, quality, gem level, requirements, corrupted, fractured, mirrored, sanctified, influences and unidentified tier.
4. Category-specific rules only when backed by data and tests.
5. Unique presets through a generic, data-driven mechanism. Do not hardcode a single unique item's special query.

PoE 2 socket filters remain excluded unless the official API supports them. PoE 1 linked-socket filtering remains supported.

## Phase 4 — Advanced panel and reference links

- Show modifier name, tier, rank, generation and tags when available.
- Provide exact/relaxed search modes and clear roll bounds.
- Keep min/max editing stable when filters are reordered.
- Improve wiki and PoEDB canonicalisation with explicit category fallbacks.
- Preserve unknown modifiers in a separate, visible section.

## Phase 5 — Optional read-only conveniences

Only after the core is stable:

- copy the normalized plain-text item to the Mac clipboard;
- save and reload named searches;
- local price history and favourites.

Chat commands, hideout/invite automation, Accessibility keystroke injection, stash-tab OCR and log-based trackers are separate products. They require explicit scope and permission review and are not part of this compatibility plan.

## Phase 6 — Verification and delivery

- Run the complete Swift test suite on macOS with full Xcode.
- Run OCR fixture tests and real GeForce NOW captures.
- Test PoE 1 and PoE 2 separately.
- Build and install with `scripts/build_app.sh`.
- Verify Screen Recording and Input Monitoring after every ad-hoc rebuild.
- Notarization is explicitly out of scope for this task.

## Definition of done

A feature is complete only when it has:

1. a parser/model representation;
2. regression tests, including negative and multi-line cases;
3. a trade-query test where applicable;
4. a macOS build and real-GFN verification;
5. documented limitations when OCR cannot supply the required data.

## Progress (2026-12-29)

Implemented on the `custom/stat-filtri` branch:

- Phase 1 parser/core: advanced `{ ... }` modifier metadata, roll ranges, multi-line mods,
  item flags, unknown-modifier preservation, and regression tests.
- Versioned curated stat metadata in `Data/<game>/stat_meta.json` (`better`, with `negate`,
  `tradeId`, `decimalPlaces`, and `rollBounds` reserved). `better: lower` drives upper query
  bounds; `notComparable` drives min+max; trade inversion transforms bounds as in EE2.
- Configurable filters in the panel: quality, map tier, area level, unidentified tier,
  non-corrupted, exclude mirrored/sanctified/fractured, item level, category/base type, and PoE 1 links.
- Map/waystone support: PoE 1 normal map base types, PoE 2 claw base types, map tier from
  properties or `Waystone (Tier X)` base names, and area level filters.
- Additive data refresh via `tools/refresh_data.py`, preserving existing entries and validating
  with `tools/check_data.py`.
- Panel metadata and conveniences: per-filter modifier name/tier/rank/generation/tags display,
  item quality/map properties, item flags (fractured/veiled/sanctified/synthesised), influences and
  the remaining technical properties (armour, DPS, block, ward…) in the header, and `Copy text` /
  `Copy link` buttons that clip the plain tooltip text or the trade-search URL to the Mac pasteboard.
- Named searches: the complete `RareSearch`/`StatFilter` model is Codable and stored as JSON in
  Application Support; menu › Searches saves, reloads and deletes searches without another OCR read.

Remaining phased work: curated `negate`/`tradeId` entries, special pseudo rules, unique presets,
item editor (augments/catalysts), local price history, and full macOS + GeForce NOW verification of
PoE 1 and PoE 2.
