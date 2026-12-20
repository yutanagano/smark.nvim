local M = {}

---Map a column in the list layer's space back into a buffer column. Every drawn
---row is written as the block indent followed by the canonical prefix for the
---nesting's level, so the row the cursor lands on makes no difference.
---
---@param ctx NestingContext
---@param col integer 0-indexed column in the list layer's space
---@return integer col
function M.to_buffer_col(ctx, col)
	return col + ctx.indent + #M.canonical_prefix(ctx.level)
end

---The indent of the quote block whose first row is `upper`: its leading
---whitespace run, counted permissively so a tab counts as one character. The
---indent is block-wide, and is re-emitted as spaces rather than as typed.
---
---@param upper integer 1-indexed first row of the block
---@return integer indent
function M.block_indent(upper)
	return #M.get_buffer_line(upper):match("^%s*")
end

---Number of quote levels lying entirely to the left of the cursor, so a cursor
---inside a prefix sees only the levels it has passed.
---
---@param line string
---@param col integer 0-indexed column number of the cursor
---@return integer level
function M.levels_left_of(line, col)
	return M.quote_level(line:sub(1, col))
end

---Advance `pos` past one quote level's prefix: any leading whitespace, a `>`,
---and one space after it. Reports whether a level was consumed.
---
---Declared ahead of its callers because Lua resolves it as an upvalue.
---@param line string
---@param pos integer 1-indexed position to scan from
---@return integer pos The position after the level, or after any whitespace
---when no level is there
---@return boolean consumed
local function skip_one_level(line, pos)
	while line:sub(pos, pos):match("%s") do
		pos = pos + 1
	end
	if line:sub(pos, pos) ~= ">" then
		return pos, false
	end
	pos = pos + 1
	if line:sub(pos, pos) == " " then
		pos = pos + 1
	end
	return pos, true
end

---Whether a row exists and carries content: its text with its own quote levels
---stripped matches `%S`. The stripped text is what counts — a bare `> `
---neighbour has raw `%S` (the `>`) but no content. Rows outside the buffer
---carry none.
---
---Declared ahead of its caller because Lua resolves it as an upvalue.
---@param rows string[] The buffer's rows, 1-indexed
---@param row integer 1-indexed row number
---@return boolean
local function row_has_inner_content(rows, row)
	local raw = rows[row]
	if raw == nil then
		return false
	end
	return M.strip_levels(raw, M.quote_level(raw)):match("%S") ~= nil
end

---Build the virtual buffer of every level in the stack: level M's buffer is
---the rows of M's range with M levels of prefix stripped. Rows from deeper
---blocks ride along as inner text, their extra prefixes surviving as literal
---content.
---
---Declared ahead of its caller because Lua resolves it as an upvalue.
---@param rows string[] The buffer's rows, 1-indexed
---@param stack QuoteLevel[]
---@return string[][] buffers Indexed by level, parallel to the stack
local function level_buffers(rows, stack)
	local buffers = {}
	for m = 1, #stack do
		local buffer = {}
		for row = stack[m].upper, stack[m].lower do
			buffer[#buffer + 1] = M.strip_levels(rows[row], m)
		end
		buffers[m] = buffer
	end
	return buffers
end

---Walk away from `cursor_row` while the neighbouring row stays at `level` or
---deeper, and report the last row of that run. `step` is -1 upwards, +1
---downwards.
---
---Declared ahead of its caller because Lua resolves it as an upvalue.
---@param rows string[] The buffer's rows, 1-indexed
---@param cursor_row integer 1-indexed row number of the cursor
---@param level integer The quote level the run must hold
---@param step integer -1 to walk up, +1 to walk down
---@return integer bound
local function expand_level(rows, cursor_row, level, step)
	local bound = cursor_row
	while true do
		local neighbour = rows[bound + step]
		if neighbour == nil or M.quote_level(neighbour) < level then
			return bound
		end
		bound = bound + step
	end
end

---Build the cursor's chain of quote levels and the per-level virtual buffers:
---one `QuoteLevel` per level 1..L, outermost first, and `buffers[m]` for the
---same levels. Pure over the rows handed in; the caller reads the buffer once.
---
---L, the nesting degree, is the one mode-dependent input: with `cursor_col`,
---the levels strictly left of the insertion point; without it, the cursor
---row's full quote level.
---
---Separator flags follow one rule: a level raises one only where the adjoining
---row carries content and the edge falls strictly inside the parent's range.
---An edge meeting the parent's edge is the end of the buffer as far as that
---level is concerned, so the separator is the parent's to raise; the root
---(level 1) has no parent and raises against the buffer's own ends.
---@param rows string[] The buffer's rows, 1-indexed
---@param cursor_row integer 1-indexed row number of the cursor
---@param cursor_col integer|nil 0-indexed column of the insertion point; nil
---outside insert mode
---@return QuoteLevel[]|nil stack Nil when the cursor is not inside a quote block
---@return string[][]|nil buffers Virtual buffers parallel to the stack
function M.level_stack_at_cursor(rows, cursor_row, cursor_col)
	local cursor_raw = rows[cursor_row]
	if cursor_raw == nil then
		return nil
	end

	local level
	if cursor_col == nil then
		level = M.quote_level(cursor_raw)
	else
		level = M.levels_left_of(cursor_raw, cursor_col)
	end
	if level == 0 then
		return nil
	end

	local stack = {}
	for m = 1, level do
		local upper = expand_level(rows, cursor_row, m, -1)
		local lower = expand_level(rows, cursor_row, m, 1)

		local parent = stack[m - 1]
		stack[m] = {
			upper = upper,
			lower = lower,
			separator_above = row_has_inner_content(rows, upper - 1) and (parent == nil or upper > parent.upper),
			separator_below = row_has_inner_content(rows, lower + 1) and (parent == nil or lower < parent.lower),
		}
	end

	return stack, level_buffers(rows, stack)
end

---Rebuild the cursor's quote block over the rows rising from below and write
---it back, replacing buffer rows `levels[1].upper` to `last_row`. The rows
---rising from below are canonicalised first so that rows nested deeper than
---the cursor's level — which ride along as literal inner text — are already in
---canonical form; the cascade's stamping then preserves that form.
---
---@param levels QuoteLevel[] The cursor's level chain, outermost first
---@param buffers string[][] Per-level virtual buffers, parallel to the chain
---@param below_rows string[] The rows rising from below into the innermost level
---@param last_row integer Last buffer row of the replacement range, 1-indexed
---@return integer separators_above Rows the cascade added above the block's top
function M.write_quote_block(levels, buffers, below_rows, last_row)
	local canonical_below = {}
	for i, row in ipairs(below_rows) do
		canonical_below[i] = M.canonicalize_line(row)
	end

	local indent = string.rep(" ", M.block_indent(levels[1].upper))
	local rows = M.cascade(levels, buffers, canonical_below, indent)
	vim.api.nvim_buf_set_lines(0, levels[1].upper - 1, last_row, false, rows)

	local separators_above = 0
	for _, level in ipairs(levels) do
		if level.separator_above then
			separators_above = separators_above + 1
		end
	end
	return separators_above
end

---Rebuild the cursor's whole quote block as canonicalised rows, walking the
---level chain innermost → outermost. `below_rows` rises from below: the
---innermost level's content once the list layer has spliced its canonicalised
---block back in, or that level's own buffer when the cursor is not in a list.
---Each level assembles its own rows around the nested output, stamps one `> `
---onto every row, then adds the bare separators its flags ask for — a bare
---separator collects prefixes only from the enclosing layers. Off-chain rows
---ride along: deeper rows keep what is nested below the cursor's level, the
---rest comes out fully canonicalised. The block's indent — the leading
---whitespace run of its first row, re-emitted as spaces — leads every row once
---the whole walk is done, so it stays outermost of all the stamped prefixes.
---@param levels QuoteLevel[] The cursor's level chain, outermost first
---@param buffers string[][] Per-level virtual buffers, parallel to the chain
---@param below_rows string[] The rows rising from below into the innermost level
---@param indent string|nil The block indent to lead every row; nil or "" adds none
---@return string[] rows The canonicalised wide block, top to bottom
function M.cascade(levels, buffers, below_rows, indent)
	local rows = below_rows

	for m = #levels, 1, -1 do
		if m < #levels then
			local nested_first = levels[m + 1].upper - levels[m].upper + 1
			local nested_last = levels[m + 1].lower - levels[m].upper + 1

			local assembled = {}
			for i = 1, nested_first - 1 do
				assembled[#assembled + 1] = buffers[m][i]
			end
			for _, row in ipairs(rows) do
				assembled[#assembled + 1] = row
			end
			for i = nested_last + 1, #buffers[m] do
				assembled[#assembled + 1] = buffers[m][i]
			end
			rows = assembled
		end

		local stamped = {}
		for _, row in ipairs(rows) do
			stamped[#stamped + 1] = M.canonical_prefix(1) .. row
		end
		if levels[m].separator_above then
			table.insert(stamped, 1, "")
		end
		if levels[m].separator_below then
			stamped[#stamped + 1] = ""
		end
		rows = stamped
	end

	if indent ~= nil and indent ~= "" then
		for i, row in ipairs(rows) do
			rows[i] = indent .. row
		end
	end

	return rows
end

---Split a quote line at the cursor, or open a continuation line below it,
---keeping the block's indent and a canonical quote prefix on both resulting
---lines. The desired cursor position is returned rather than applied, because
---setting the cursor while still in normal mode can clamp it to the last
---character.
---
---The split is applied to the raw rows first; the stack and virtual buffers are
---then rebuilt from the post-split rows and the cascade re-canonicalises the
---whole quote block over them, dropping any bespoke separator logic.
---
---@param row integer 1-indexed row number of the cursor
---@param col integer|nil 0-indexed column number of the cursor; nil means
---the cursor is treated as being at the end of the line
---@return boolean handled False if the line is not inside a quote block
---@return integer[]|nil cursor_pos Desired cursor position as {row, col}
function M.continue_quote_line(row, col)
	local rows = vim.api.nvim_buf_get_lines(0, 0, -1, false)
	local line = rows[row]
	if line == nil then
		return false
	end

	-- Only the levels the cursor has actually passed count here, so splitting a
	-- line from inside its own prefix splits at that point instead of at the line's
	-- full level.
	local level
	if col == nil then
		level = M.quote_level(line)
	else
		level = M.levels_left_of(line, col)
	end
	if level == 0 then
		return false
	end

	-- Split the row's content at the split point and put both halves behind a
	-- canonical prefix for the level; the cascade re-canonicalises them.
	local content = M.strip_levels(line, level)
	local split
	if col == nil then
		split = #content
	else
		split = math.max(col - (#line - #content), 0)
	end
	local prefix = M.canonical_prefix(level)
	rows[row] = prefix .. content:sub(1, split)
	table.insert(rows, row + 1, prefix .. content:sub(split + 1))

	-- The cursor lands on the lower half, just past the prefix.
	local cursor_row = row + 1
	local stack, buffers = M.level_stack_at_cursor(rows, cursor_row, #prefix)
	if stack == nil or buffers == nil then
		return false
	end

	-- The stack was built on the post-split rows, where the inserted line shifted
	-- every row below the split down by one, so the block's live-buffer range is
	-- one row shorter at the bottom than the post-split one.
	local separators_above = M.write_quote_block(stack, buffers, buffers[#stack], stack[1].lower - 1)

	-- The cascade inserts a bare separator above every level that asks for one and
	-- each of those lands above the continuation, so the cursor drops that many
	-- rows; the column counts the block indent the cascade leads every row with.
	return true, { cursor_row + separators_above, M.block_indent(stack[1].upper) + #prefix }
end

---Canonicalise the whole quote block containing the cursor row by rebuilding it
---with the cascade, the list layer skipped: the rows rising from below are the
---innermost level's own buffer. Does nothing when the cursor row is not inside a
---quote block.
---
---@param cursor_row integer 1-indexed row number of the cursor
function M.canonicalize_wide_block(cursor_row)
	local rows = vim.api.nvim_buf_get_lines(0, 0, -1, false)
	local stack, buffers = M.level_stack_at_cursor(rows, cursor_row, nil)
	if stack == nil or buffers == nil then
		return
	end

	M.write_quote_block(stack, buffers, buffers[#stack], stack[1].lower)
end

---@param row integer 1-indexed row number
---@return string|nil line The line content, or nil if the row is outside the
---buffer
function M.get_buffer_line(row)
	if row < 1 or row > vim.api.nvim_buf_line_count(0) then
		return nil
	end
	return vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
end

---Re-emit a line at its own quote level in canonical form. A row's level is
---never capped to a neighbour's, so a more deeply quoted row keeps its depth.
---
---@param line string
---@return string
function M.canonicalize_line(line)
	local level = M.quote_level(line)
	return M.canonical_prefix(level) .. M.strip_levels(line, level)
end

---@param line string
---@return integer level Number of leading quote levels
function M.quote_level(line)
	local level = 0
	local pos = 1
	while true do
		local next_pos, consumed = skip_one_level(line, pos)
		if not consumed then
			break
		end
		level = level + 1
		pos = next_pos
	end
	return level
end

---@param line string
---@param k integer Number of quote levels to remove
---@return string content The line without its leading quote levels
function M.strip_levels(line, k)
	local pos = 1
	for _ = 1, k do
		pos = skip_one_level(line, pos)
	end
	return line:sub(pos)
end

---@param k integer
---@return string prefix Canonical quote prefix for k levels
function M.canonical_prefix(k)
	return string.rep("> ", k)
end

return M
