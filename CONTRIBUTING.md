# Contributing

1. Fork and create a branch for the change.
2. Keep new widgets native Studio-client Luau with local demonstration data. Do not add executor, telemetry, external code loading, real gameplay automation, credentials or private user information.
3. Preserve original copyright notices and document changes to MPL/MIT-covered source. Keep separately licensed optional asset packs out of core.
4. Run the pinned Luau compiler and structural test: `python scripts/check.py /path/to/luau-tools`.
5. Build the Rojo showcase and verify Studio Play through the affected entry point. Include a clear reproduction, actual outputs and limitations. Do not claim a benchmark or interaction pass without measuring it.
6. Keep changes focused; add or update documentation, source manifest and regression fixtures when relevant.

A change that affects native appearance should include a privacy-checked screenshot from Studio. Do not include personal account details.
