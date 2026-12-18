# AGENTS.md

Neovim plugin (pure Lua, no build step) for writing and manipulating
Prettier-style Markdown lists in `markdown` / `text` buffers.

## Tests

- Run with `make test` (needs `nvim` and `deps/mini.nvim`, which `make` clones;
  `deps/` is gitignored). Tests use `mini.test` and drive a child Neovim started
  with `scripts/minimal_init.lua`; each test file restarts the child and calls
  `require('smark').setup()`.
- CI (`.github/workflows/ci.yml`) only runs `make test` on PRs against `main`.

## Style

- Tabs for indentation, following the existing files.
- Formatted with `stylua` at its default settings; there is no `.stylua.toml`.
- Type annotations on functions via LuaLS `---@` comments. Every shared class
  (`ListItem`, `IndentRule`, `TextBlockBounds`, `CursorCoords`,
  `LiCursorCoords`, `QuoteLine`, `QuoteContext`, `TextEdit`) is declared in
  `lua/smark/types.lua`, which holds annotations only and is required by nobody.
- Name functions after the direction they move data:
  - `read_` / `parse_` — buffer → model
  - `render_` / `write_` — model → buffer
  - `apply_` / `toggle_` — mutate the model in place
  - `to_` / `from_` — convert between representations
- Shared vocabulary for the list layer: `block` (the list block, an array of
  `ListItem`), `bounds` (`TextBlockBounds` for the whole block), `item_bounds`
  (the bounds of one scanned item), `source_lines` (buffer text as read) and
  `edit` (a `TextEdit`, the model rendered back to a replacement range).
  Prefer these over `li_block`, `li_array`, `li_bounds`, `read_time_lines`,
  `write_time_lines` and `drawn_lines`, which are retired.

## The two layers

Two independent models sit on top of each other, and neither may learn about the
other:

- **`QuoteContext`** (`quote.lua`) describes the quote block around the cursor.
  It is pure data and knows nothing about lists. Rows are reported at their own
  level; nothing is nilled out or capped to a neighbour's level.
- **The list layer** (`buffer.lua`, `list_item.lua`, `format.lua`,
  `list_manipulation.lua`) reads a block of rows out of the context through
  `buffer.read_row` and knows nothing about quotes.

`buffer.read_row` owns the policy of where a block ends: only rows at the
cursor's own quote level belong to it. The handoff between the two is a
`TextEdit`, computed by `render.compute_drawn_block` and written by
`buffer.write_edit`.

No module drives another through a closure; a module receives data and returns
values.
