-- The data model, in one place. Nothing requires this file: it holds only
-- `---@class` annotations, which LuaLS reads from every file in the workspace.
--
-- Two independent models sit on top of each other. The quote layer describes the
-- nesting around a cursor and knows nothing about lists; the list layer then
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

---@class ListBlock A list block read out of the buffer, ready to be mutated and
---written back. The list layer's unit of work: `read_list_block_at_cursor`
---produces one, a `list_manipulation` function mutates it, and
---`write_list_block` renders it again. `cursor` is mutated in place, so it stays
---valid across a mutation. Row numbers in `bounds` are virtual: they count from
---the top of the quote nesting the block was read through, not from the top of
---the buffer.
---@field bounds TextBlockBounds The block's extent, in virtual rows.
---@field block ListItem[] The items, in document order.
---@field source_lines string[] The block's rows as read, one entry per row.
---@field cursor LiCursorCoords Where the cursor sits, relative to the items.
---@field ctx NestingContext The quote nesting the block was read through.
---@field separator_above boolean A blank row is needed above the block.
---@field separator_below boolean A blank row is needed below the block.

---@class ItemRead The result of reading one list item around a row: the item,
---its extent within the buffer it was read from, its rows as read, and the
---preamble length of the row the read started from.
---@field li ListItem
---@field upper integer First row of the item
---@field lower integer Last row of the item
---@field source_lines string[] The item's rows, exactly as read
---@field preamble_len integer Characters before the content on the row the read
---started from

---@class ListItem
---@field indent_rules IndentRule[] Specs for each indentation level up until the current one.
---@field is_task boolean
---@field is_completed boolean True if task which is marked completed.
---@field position_number integer The number of the list item (relevant if ordered list).
---@field content string[] The text content of the list item. Each string in the array will be rendered on a new line.

---@class IndentRule
---@field is_ordered boolean
---@field num_spaces integer The number of spaces to indent to be at this indent level

---@class QuoteLevel One layer of quote nesting around the cursor: the
---maximal contiguous run of buffer rows at this quote level or deeper that
---contains the cursor. The quote layer builds a chain of these, outermost
---first; the cascade walks it from innermost outward.
---@field upper integer First row of the layer's range, 1-indexed.
---@field lower integer Last row of the layer's range, 1-indexed.
---@field separator_above boolean A bare blank row is needed above the layer.
---@field separator_below boolean A bare blank row is needed below the layer.

---@class NestingContext The quote nesting a list block was read through: the
---cursor's chain of quote levels and the per-level virtual buffers, plus the
---offsets that map the list layer's virtual rows back to buffer rows. Outside a
---quote block `levels` and `buffers` are nil, `vupper` is 1 and `level` is 0, so
---virtual and buffer rows coincide.
---@field levels QuoteLevel[]|nil The cursor's level chain, outermost first.
---@field buffers string[][]|nil Per-level virtual buffers, parallel to `levels`.
---@field vupper integer The buffer row that virtual row 1 maps to.
---@field indent integer The quote block's leading-whitespace width, re-emitted as spaces.
---@field level integer The cursor's nesting degree; 0 outside a quote block.

---@class TextEdit A replacement range handed from the list block to the writer
---that writes it. Rows are numbered from 1 within `lines`; `cursor_row` counts
---within `lines` too, so it never depends on where in the buffer the range sits.
---@field upper integer First row the range replaces.
---@field lines string[] Replacement text, one entry per row of the range.
---@field insert_rows integer[] Indices into `lines` at which a row is new
---rather than an edit of an existing one.
---@field cursor_row integer Row of the cursor within `lines`.
