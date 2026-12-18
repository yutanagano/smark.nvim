local M = {}

---Build the quote context for the cursor. Every row is reported at its own
---level and no shallower row is nilled out: deciding where a list block ends
---belongs to the list layer, not to this one.
---
---A cursor row outside any quote block gets a level-0 context spanning the
---whole buffer, so there is only ever one read path.
---
---@param cursor_row integer 1-indexed row number of the cursor
---@param cursor_col integer|nil 0-indexed column number of the cursor; nil
---treats the cursor as sitting at the end of the line
---@return QuoteContext ctx
function M.at_cursor(cursor_row, cursor_col)
	local upper, lower = M.wide_block_bounds(cursor_row)
	if upper == nil then
		return {
			upper = 1,
			lower = vim.api.nvim_buf_line_count(0),
			indent = 0,
			level = 0,
			cursor_prefix_len = 0,
		}
	end

	local cursor_raw = M.get_buffer_line(cursor_row)
	local cursor_level = M.quote_level(cursor_raw)

	return {
		upper = upper,
		lower = lower,
		indent = M.block_indent(upper),
		level = cursor_level,
		cursor_prefix_len = #cursor_raw - #M.strip_levels(cursor_raw, cursor_level),
	}
end

---Map a buffer column on the cursor row into the column space the list layer
---reads and writes. The prefix consumed is the one the row actually has, which
---is not necessarily the canonical width.
---
---@param ctx QuoteContext
---@param col integer 0-indexed buffer column
---@return integer col
function M.to_inner_col(ctx, col)
	return math.max(col - ctx.cursor_prefix_len, 0)
end

---Map a column in the list layer's space back into a buffer column. Every drawn
---row is written as the block indent followed by the canonical prefix for the
---block's level, so the row the cursor lands on makes no difference.
---
---@param ctx QuoteContext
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

---Read one buffer row as its own quote level and the text inside it.
---
---@param row integer 1-indexed row number
---@return QuoteLine|nil nil when the row is outside the buffer
function M.quote_line(row)
	local raw = M.get_buffer_line(row)
	if raw == nil then
		return nil
	end
	local level = M.quote_level(raw)
	return { level = level, inner = M.strip_levels(raw, level) }
end

---Render a list block edit as the rows that replace the whole quote block. The
---rows above and below the list block ride along, canonicalised at their own
---level. `insert_rows` plays no part: this replaces the block in one call, so a
---new row is not distinguished from an edited one.
---
---@param ctx QuoteContext
---@param edit TextEdit
---@param bounds TextBlockBounds Bounds of the list block inside the quote block
---@return string[] lines
---Re-emit a run of buffer rows canonicalised at their own level, behind the
---block's indent.
---
---Declared ahead of its callers because Lua resolves it as an upvalue.
---@param indent string
---@param upper integer
---@param lower integer
---@return string[]
local function canonicalize_rows(indent, upper, lower)
	local rows = {}

	for row = upper, lower do
		rows[#rows + 1] = indent .. M.canonicalize_line(M.get_buffer_line(row))
	end

	return rows
end

function M.render_quote_block(ctx, edit, bounds)
	local indent = string.rep(" ", ctx.indent)
	local prefix = M.canonical_prefix(ctx.level)
	local lines = canonicalize_rows(indent, ctx.upper, bounds.upper - 1)

	for _, s in ipairs(edit.lines) do
		lines[#lines + 1] = indent .. prefix .. s
	end
	for _, row in ipairs(canonicalize_rows(indent, bounds.lower + 1, ctx.lower)) do
		lines[#lines + 1] = row
	end

	return lines
end

---Split a quote line at the cursor, or open a continuation line below it,
---keeping the block's indent and a canonical quote prefix on both resulting
---lines. The desired
---cursor position is returned rather than applied, because setting the
---cursor while still in normal mode can clamp it to the last character.
---
---@param row integer 1-indexed row number of the cursor
---@param col integer|nil 0-indexed column number of the cursor; nil means
---the cursor is treated as being at the end of the line
---@return boolean handled False if the line is not inside a quote block
---@return integer[]|nil cursor_pos Desired cursor position as {row, col}
function M.continue_quote_line(row, col)
	local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
	-- Only the levels the cursor has actually passed count here, so splitting a
	-- line from inside its own prefix splits at that point instead of at the line's
	-- full level. Nothing else is column-aware: list detection, canonicalisation
	-- and indentation all work from the line.
	local level = col == nil and M.quote_level(line) or M.levels_left_of(line, col)
	if level == 0 then
		return false
	end

	local content = M.strip_levels(line, level)
	-- The block's indent leads the prefix, exactly as the list block writer emits
	-- it. `level` being non-zero means the row is a quote row, so the bounds exist.
	local block_upper = M.wide_block_bounds(row)
	local prefix = string.rep(" ", M.block_indent(block_upper)) .. M.canonical_prefix(level)
	local split
	if col == nil then
		split = #content
	else
		split = math.max(col - (#line - #content), 0)
	end

	vim.api.nvim_buf_set_lines(0, row - 1, row, false, {
		prefix .. content:sub(1, split),
		prefix .. content:sub(split + 1),
	})

	return true, { row + 1, #prefix }
end

---Canonicalise every line of the wide quote block containing the cursor row,
---re-emitting each at its own quote level. Does nothing when the cursor row is
---not inside a quote block.
---
---@param cursor_row integer 1-indexed row number of the cursor
function M.canonicalize_wide_block(cursor_row)
	local wide_upper, wide_lower = M.wide_block_bounds(cursor_row)
	if wide_upper == nil then
		return
	end

	local indent = string.rep(" ", M.block_indent(wide_upper))
	vim.api.nvim_buf_set_lines(0, wide_upper - 1, wide_lower, false, canonicalize_rows(indent, wide_upper, wide_lower))
end

---The contiguous run of quote lines (quote level >= 1) containing the cursor
---row, extended up and down until a level-0 line or the buffer edge.
---
---@param cursor_row integer 1-indexed row number of the cursor
---@return integer|nil upper First row of the wide block, or nil if the cursor
---row is not inside a quote block
---@return integer|nil lower Last row of the wide block
function M.wide_block_bounds(cursor_row)
	local cursor_raw = M.get_buffer_line(cursor_row)
	if cursor_raw == nil or M.quote_level(cursor_raw) == 0 then
		return nil
	end

	local wide_upper = cursor_row
	while wide_upper > 1 do
		local raw = M.get_buffer_line(wide_upper - 1)
		if raw == nil or M.quote_level(raw) == 0 then
			break
		end
		wide_upper = wide_upper - 1
	end

	local wide_lower = cursor_row
	while wide_lower < vim.api.nvim_buf_line_count(0) do
		local raw = M.get_buffer_line(wide_lower + 1)
		if raw == nil or M.quote_level(raw) == 0 then
			break
		end
		wide_lower = wide_lower + 1
	end

	return wide_upper, wide_lower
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
	local pos = 1
	local level = 0
	while true do
		while line:sub(pos, pos):match("%s") do
			pos = pos + 1
		end
		if line:sub(pos, pos) ~= ">" then
			break
		end
		level = level + 1
		pos = pos + 1
		if line:sub(pos, pos) == " " then
			pos = pos + 1
		end
	end
	return level
end

---@param line string
---@param k integer Number of quote levels to remove
---@return string content The line without its leading quote levels
function M.strip_levels(line, k)
	local pos = 1
	for _ = 1, k do
		while line:sub(pos, pos):match("%s") do
			pos = pos + 1
		end
		if line:sub(pos, pos) == ">" then
			pos = pos + 1
			if line:sub(pos, pos) == " " then
				pos = pos + 1
			end
		end
	end
	return line:sub(pos)
end

---@param k integer
---@return string prefix Canonical quote prefix for k levels
function M.canonical_prefix(k)
	return string.rep("> ", k)
end

return M
