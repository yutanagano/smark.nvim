-- The data model, in one place. Nothing requires this file: it holds only
-- `---@class` annotations, which LuaLS reads from every file in the workspace.
--
-- Two independent models sit on top of each other. A QuoteContext describes the
-- quote block a cursor is in and knows nothing about lists; the list layer then
-- reads a block of rows out of it through `buffer.read_row` and knows nothing
-- about quotes. `TextEdit` is the handoff between the two.

---@class TextBlockBounds
---@field upper integer 1-indexed upper bound line number
---@field lower integer 1-indexed lower bound line number

---@class CursorCoords
---@field row integer 1-indexed row number of cursor
---@field col integer 0-indexed column number of cursor

---@class LiCursorCoords
---@field list_index integer index of list item that the cursor is inside
---@field content_lnum integer 1-indexed line number relative to the list item contents that the cursor is on
---@field col 0-indexed column number of cursor

---@class ListItem
---@field indent_rules IndentRule[] Specs for each indentation level up until the current one.
---@field is_task boolean
---@field is_completed boolean True if task which is marked completed.
---@field position_number integer The number of the list item (relevant if ordered list).
---@field content string[] The text content of the list item. Each string in the array will be rendered on a new line.

---@class IndentRule
---@field is_ordered boolean
---@field num_spaces integer The number of spaces to indent to be at this indent level

---@class QuoteLine
---@field level integer The row's own quote level, uncapped.
---@field inner string The row with exactly that many levels stripped.

---@class QuoteContext
---@field upper integer|nil First row of the quote block.
---@field lower integer|nil Last row of the quote block.
---@field indent integer Leading-space count of the block's first row, applied block-wide.
---@field level integer The cursor row's quote level, ignoring the cursor column.
---@field cursor_level integer The cursor row's quote level, honouring the cursor column.
---@field cursor_prefix_len integer Characters the cursor row's own quote prefix
---actually occupies, which need not be the canonical width.
---@field line fun(row: integer): QuoteLine|nil The row's own level and inner text, nil outside the buffer.

---@class TextEdit A replacement range handed from the list block to the writer
---that writes it. Rows are numbered from 1 within `lines`; `cursor_row` counts
---within `lines` too, so it never depends on where in the buffer the range sits.
---@field upper integer First row the range replaces.
---@field lines string[] Replacement text, one entry per row of the range.
---@field insert_rows integer[] Indices into `lines` at which a row is new
---rather than an edit of an existing one.
---@field cursor_row integer Row of the cursor within `lines`.
