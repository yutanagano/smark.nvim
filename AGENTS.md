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
- Type annotations on functions via LuaLS `---@` comments; shared classes
  (`ListItem`, `TextBlockBounds`, `CursorCoords`, `LiCursorCoords`, `TextScope`)
  are documented where they're defined.
