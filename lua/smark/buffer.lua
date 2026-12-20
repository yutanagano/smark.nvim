local cursor = require("smark.cursor")
local format = require("smark.format")
local parse = require("smark.parse")
local quote = require("smark.quote")
local render = require("smark.render")

local M = {}

---The readers and the splice below are declared ahead of their callers because
---Lua resolves them as upvalues.

---Read the list item whose rows contain `row`, and those rows with it. An item
---starts at the nearest marker at or above `row` and runs down to the first row
---that cannot belong to it, so a row that is itself a continuation line still
---finds the item it belongs to.
---
---IMPORTANT: The returned list item is not yet fully defined. Its indent rules
---are whatever the line itself said, so nothing is known about the levels above
---it, and `position_number` is unset until `format.fix` has run over the whole
---block.
---
---The virtual buffer is the list layer's whole world: its rows are the innermost
---quote level's content with deeper rows riding along as literal text, and its
---two edges bound the block exactly as the real buffer's edges do.
---@param vbuffer string[] The list layer's rows, 1-indexed
---@param row integer 1-indexed virtual row number to read from
---@return ListItem|nil li nil when `row` is not inside a list item
---@return integer upper First row of the item
---@return integer lower Last row of the item
---@return string[] source_lines The item's rows, exactly as read
---@return integer preamble_len Characters before the content on `row`, as read
local function read_item_around(vbuffer, row)
	local raw_line = M.read_row(vbuffer, row)
	if raw_line == nil then
		---@diagnostic disable-next-line: missing-return-value
		return nil
	end

	local li, content_line, cursor_line_preamble_len = parse.pattern_match_line(raw_line)
	if li == nil and parse.line_confirmed_not_in_li(content_line, cursor_line_preamble_len) then
		---@diagnostic disable-next-line: missing-return-value
		return nil
	end

	local upper = row
	local source_lines = { raw_line }
	local content = { content_line }

	if li == nil then
		for marker_row = row - 1, 1, -1 do
			local row_above = M.read_row(vbuffer, marker_row)
			if row_above == nil then
				---@diagnostic disable-next-line: missing-return-value
				return nil
			end

			local marker, continuation, preamble_len_above = parse.pattern_match_line(row_above)
			if parse.line_confirmed_not_in_li(continuation, preamble_len_above) then
				---@diagnostic disable-next-line: missing-return-value
				return nil
			end

			table.insert(content, 1, continuation)
			table.insert(source_lines, 1, row_above)

			if marker ~= nil then
				li = marker
				upper = marker_row
				break
			end
		end

		if li == nil then
			---@diagnostic disable-next-line: missing-return-value
			return nil
		end
	end

	local lower = row
	for continuation_row = row + 1, #vbuffer do
		local row_below = M.read_row(vbuffer, continuation_row)
		if row_below == nil then
			break
		end

		local marker, continuation, continuation_preamble_len = parse.pattern_match_line(row_below)
		if marker ~= nil or parse.line_confirmed_not_in_li(continuation, continuation_preamble_len) then
			break
		end

		table.insert(content, continuation)
		table.insert(source_lines, row_below)
		lower = continuation_row
	end

	li.content = content

	return li, upper, lower, source_lines, cursor_line_preamble_len
end

---Whether a row is there at all and carries visible text, as far as the list
---layer can see it. The virtual buffer is the list layer's whole world: a row
---outside it is the same as a row outside the buffer, so a block at the edge of
---its world needs no separator on that side — keeping the quote block's outer
---boundaries separated is the quote layer's job. Inside the world, any row that
---carries text counts as content, so a nested quote row still triggers a
---separator.
---@param vbuffer string[] The list layer's rows, 1-indexed
---@param row integer 1-indexed virtual row number
---@return boolean
local function row_has_content(vbuffer, row)
	local text = vbuffer[row]
	return text ~= nil and text:match("%S") ~= nil
end

---Splice a rendered list block back into the virtual buffer it was read from,
---replacing the rows the block occupied with the freshly rendered ones.
---@param vbuffer string[] The list layer's rows, 1-indexed
---@param bounds TextBlockBounds The block's extent within the virtual buffer
---@param edit_lines string[] The rendered block
---@return string[] rows The virtual buffer with the block replaced
local function splice(vbuffer, bounds, edit_lines)
	local rows = {}
	for i = 1, bounds.upper - 1 do
		rows[#rows + 1] = vbuffer[i]
	end
	for _, s in ipairs(edit_lines) do
		rows[#rows + 1] = s
	end
	for i = bounds.lower + 1, #vbuffer do
		rows[#rows + 1] = vbuffer[i]
	end
	return rows
end

---Read the list block at the cursor: the read-once orchestration. Reads the
---buffer once, builds the cursor's quote nesting, maps the cursor into the
---innermost level's virtual rows, and hands both to the pure reader. The mode
---is the one input the caller cannot know: insert mode counts only the levels
---the cursor has passed, so a cursor inside a prefix sees a shallower world.
---@return ListBlock|nil nil if the cursor is not inside a list block
function M.read_list_block_at_cursor()
	local rows = vim.api.nvim_buf_get_lines(0, 0, -1, false)
	local cursor_row, cursor_col = table.unpack(vim.api.nvim_win_get_cursor(0))

	local stack, buffers = quote.level_stack_at_cursor(rows, cursor_row, vim.fn.mode() == "i" and cursor_col or nil)

	if stack == nil or buffers == nil then
		return M.read_list_block(rows, cursor_row, cursor_col, {
			levels = nil,
			buffers = nil,
			vupper = 1,
			indent = 0,
			level = 0,
		})
	end

	local level = #stack
	local innermost = stack[level]
	local cursor_raw = rows[cursor_row]
	local prefix_len = #cursor_raw - #quote.strip_levels(cursor_raw, level)

	return M.read_list_block(buffers[level], cursor_row - innermost.upper + 1, math.max(cursor_col - prefix_len, 0), {
		levels = stack,
		buffers = buffers,
		vupper = innermost.upper,
		indent = quote.block_indent(stack[1].upper),
		level = level,
	})
end

---Read the list block out of a virtual buffer: pure over the rows and cursor
---handed in, with no buffer I/O. Row numbers are virtual — 1 is the first row of
---the buffer — and the caller maps them back to the buffer at the edges.
---@param vbuffer string[] The list layer's rows, 1-indexed
---@param cursor_row integer 1-indexed virtual row of the cursor
---@param cursor_col integer 0-indexed virtual column of the cursor
---@param ctx NestingContext The quote nesting the block was read through
---@return ListBlock|nil nil if the cursor is not inside a list block
function M.read_list_block(vbuffer, cursor_row, cursor_col, ctx)
	local li, upper, lower, source_lines, preamble_len = read_item_around(vbuffer, cursor_row)
	if li == nil then
		return nil
	end

	local list_block = {
		bounds = { upper = upper, lower = lower },
		block = { li },
		source_lines = source_lines,
		ctx = ctx,
		separator_above = false,
		separator_below = false,
	}

	while upper > 1 do
		local prev_li, prev_upper, _, prev_source_lines = read_item_around(vbuffer, upper - 1)
		if prev_li == nil then
			break
		end

		upper = prev_upper
		table.insert(list_block.block, 1, prev_li)
		for i, line in ipairs(prev_source_lines) do
			table.insert(list_block.source_lines, i, line)
		end
	end

	while lower < #vbuffer do
		local next_li, _, next_lower, next_source_lines = read_item_around(vbuffer, lower + 1)
		if next_li == nil then
			break
		end

		lower = next_lower
		table.insert(list_block.block, next_li)
		for _, line in ipairs(next_source_lines) do
			table.insert(list_block.source_lines, line)
		end
	end

	list_block.bounds.upper = upper
	list_block.bounds.lower = lower
	list_block.separator_above = row_has_content(vbuffer, upper - 1)
	list_block.separator_below = row_has_content(vbuffer, lower + 1)

	local li_index, content_lnum = cursor.make_relative_to_containing_li(cursor_row, list_block)
	list_block.cursor = { list_index = li_index, content_lnum = content_lnum, col = cursor_col }
	format.fix(list_block.block, list_block.cursor, preamble_len)

	return list_block
end

---Render the list block back into the buffer, and report the row the cursor
---should land on afterwards. A block inside a quote block is spliced back into
---the innermost virtual buffer and the whole quote block is rebuilt by the
---cascade, which also drops the separators the level flags ask for; a plain
---block is rewritten row by row.
---
---The reported row maps the cursor's virtual position back to the buffer: the
---cascade inserts one row above the cursor for every level whose `separator_above`
---flag is set, and the innermost level sits `vupper` rows down from virtual row 1.
---@param list_block ListBlock
---@param new_line_at_cursor? boolean Set to true if the mutation has already
---generated a new row at the cursor, so the writer inserts it rather than
---editing a row that was already there.
---@return integer row
function M.write_list_block(list_block, new_line_at_cursor)
	local ctx = list_block.ctx
	local cursor_row = cursor.to_absolute_row(list_block)
	local edit = render.compute_edit(list_block, cursor_row, new_line_at_cursor)

	if ctx.levels == nil then
		render.write_edit(edit, list_block)
		return list_block.bounds.upper + edit.cursor_row - 1
	end

	local below_rows = splice(ctx.buffers[#ctx.levels], list_block.bounds, edit.lines)
	-- Canonicalise the rows rising from below so that rows nested deeper than the
	-- cursor's level — which ride along as literal inner text — are already in
	-- canonical form before the cascade stamps its prefixes back on.
	for i, row in ipairs(below_rows) do
		below_rows[i] = quote.canonicalize_line(row)
	end
	local indent = string.rep(" ", ctx.indent)
	local final_rows = quote.cascade(ctx.levels, ctx.buffers, below_rows, indent)

	local wide = ctx.levels[1]
	vim.api.nvim_buf_set_lines(0, wide.upper - 1, wide.lower, false, final_rows)

	local separators_above = 0
	for _, level in ipairs(ctx.levels) do
		if level.separator_above then
			separators_above = separators_above + 1
		end
	end

	return list_block.bounds.upper + edit.cursor_row - 1 + ctx.vupper + separators_above - 1
end

---The text the list layer reads for a row, or nil when the row ends the block.
---
---The list layer owns this policy, not the quote layer: the block spans only the
---rows of the list layer's world, and a row that still carries a quote prefix
---once its own level's prefixes are stripped belongs to a deeper block, so it
---ends this one rather than being read as list text.
---@param vbuffer string[] The list layer's rows, 1-indexed
---@param row integer 1-indexed virtual row number
---@return string|nil
function M.read_row(vbuffer, row)
	local text = vbuffer[row]
	if text == nil or text:match("^%s*>") then
		return nil
	end
	return text
end

return M
