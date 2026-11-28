# DataDigger (Performance & Global Filter Fork)

A dynamic, open source dataviewer for Progress / OpenEdge databases, based on [DataDigger](https://github.com/patrickTingen/DataDigger) by Patrick Tingen.

## What's Improved in This Fork

### Performance Optimizations
- **O(N) INI Configuration Parsing** (`DataDiggerLib.p` → `readConfigFile`): Replaced `ENTRY(iLine, cFile, "~n")` on `LONGCHAR` (O(N²)) with a single-pass `INDEX` + `SUBSTRING` scan.
- **Indexed Field Cache & Reduced Lookups** (`DataDigger.i`, `DataDiggerLib.p`): Added `idxDbTable` index on `ttFieldCache`, cached `_Field` buffer-field handles in `getFields`, replaced `CAN-DO` with `LOOKUP` for index field lists, and fixed `_File` buffer handle and `MEMPTR` leaks (`getUserName` is now cached).
- **Linear Wildcard Field Filtering** (`DataDiggerLib.p` → `getTablesFiltered`): Replaced `ENTRY(iField, ttTable.cFields)` loops with single-pass `INDEX` + `SUBSTRING` scanning.
- **Faster Browse Row Display & Scrolling** (`wDataDigger.w`, `DataDiggerLib.p`): Cached visible column metadata in `ttRowDisplay`, skipped hidden columns/filters, reused query/buffer handles in `reopenFieldBrowse` and `reopenIndexBrowse`, and removed dead column-scan work in `resizeFilterFields`.
- **Faster Data Dumps & Imports** (`wDump.w`, `wImportLoad.w`): Precomputed field handles and formats in `ttDumpField` across CSV, HTML, TXT, `.d`, 4GL, and Excel dumps, and precomputed key-field handles in `loadData`.

### New Features
- **Enter-Only Table Search** (`wDataDigger.w`): Typing in the table filter box (`fiTableFilter`) no longer triggers a search on every keystroke—it waits until you press **Enter**.
- **Configurable Global Field Filter** (`wDataDigger.w`): Three persistent controls in the query bar:
  - **Field Name** (`Field`): Any non-extent field name to filter on globally (e.g. `company`, `custnum`, `tenant_id`, persisted in `DataDigger:GlobalFilterField`).
  - **Value** (`Value`): Single value (e.g. `1`, `ABC`) or comma-separated list (e.g. `1,2`). Automatically formatted for `CHARACTER`, `INTEGER`/`INT64`, `DECIMAL`, and `LOGICAL` fields.
  - **Tables (`*`)**: Comma-separated table names/wildcards (e.g. `order*,customer` or `*,!temp*`), or empty / `*` to apply to all tables containing that field.
- **Schema Tools (`wSchemaTools.w` & `tools/`)**: Accessible from the Tools sidebar (**Schema Tools**):
  - **Incremental `.df` Generator & Index-Batch Splitter**: Compares two connected databases using `prodict/dump_inc.p` and automatically splits `ADD INDEX` deltas into `01_schema_non_index.df`, `02_indexes_part_01.df`, etc. when exceeding the configured max indexes per file (default `10`).
  - **Refresh Local Empty DB**: Runs `tools/Refresh-LocalDb.ps1` (with `.st` extent rewriting, staging, `prostrct repair`, and `-DeployOnly` support) from within DataDigger.

## Getting Started

1. Extract the archive to its own folder.
2. Add your database connection parameters to `DataDigger.pf` (or pass your own `.pf` file).
3. Launch with `prowin.exe -pf DataDigger.pf` (or double-click `DataDigger.pf`).

## License & Attribution

Originally created by **Patrick Tingen** ([patrickTingen/DataDigger](https://github.com/patrickTingen/DataDigger)).
Licensed under the **MIT License** — see [LICENSE](LICENSE) for details.
