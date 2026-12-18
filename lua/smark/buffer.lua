local cursor = require("smark.cursor")
local format = require("smark.format")
local parse = require("smark.parse")
local quote = require("smark.quote")
local render = require("smark.render")

local M = {}

---The two readers below are declared ahead of their caller because Lua resolves
---them as upvalues.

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
---@param ctx QuoteContext
---@param row integer 1-indexed row number to read from
---@return ListItem|nil li nil when `row` is not inside a list item
---@return integer upper First row of the item
---@return integer lower Last row of the item
---@return string[] source_lines The item's rows, exactly as read
---@return integer preamble_len Characters before the content on `row`, as read
local function read_item_around(ctx, row)
	local buf_line_count = vim.api.nvim_buf_line_count(0)
	local raw_line = M.read_row(ctx, row)
	if raw_line == nil then
		return nil
	end

	local li, content_line, cursor_line_preamble_len = parse.pattern_match_line(raw_line)
	if li == nil and parse.line_confirmed_not_in_li(content_line, cursor_line_preamble_len) then
		return nil
	end

	local upper = row
	local source_lines = { raw_line }
	local content = { content_line }

	if li == nil then
		for marker_row = row - 1, 1, -1 do
			local row_above = M.read_row(ctx, marker_row)
			if row_above == nil then
				return nil
			end

			local marker, continuation, preamble_len_above = parse.pattern_match_line(row_above)
			if parse.line_confirmed_not_in_li(continuation, preamble_len_above) then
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
			return nil
		end
	end

	local lower = row
	for continuation_row = row + 1, buf_line_count do
		local row_below = M.read_row(ctx, continuation_row)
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

---Whether a row is there at all and carries text. That is what tells the writer
---a blank separator row is needed between the block and whatever adjoins it.
---@param ctx QuoteContext
---@param row integer
---@return boolean
local function row_is_non_blank(ctx, row)
	local text = M.read_row(ctx, row)
	return text ~= nil and text ~= ""
end

---Check if the cursor is currently inside of a list block. If it is, then read
---the block it belongs to.
---
---@return ListBlock|nil nil if the cursor is not inside a list block
function M.read_list_block_at_cursor()
	local cursor_row, cursor_col = table.unpack(vim.api.nvim_win_get_cursor(0))
	local ctx = quote.at_cursor(cursor_row, cursor_col)
	local li, upper, lower, source_lines, preamble_len = read_item_around(ctx, cursor_row)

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
		local prev_li, prev_upper, _, prev_source_lines = read_item_around(ctx, upper - 1)
		if prev_li == nil then
			break
		end

		upper = prev_upper
		table.insert(list_block.block, 1, prev_li)
		for i, line in ipairs(prev_source_lines) do
			table.insert(list_block.source_lines, i, line)
		end
	end

	while lower < vim.api.nvim_buf_line_count(0) do
		local next_li, _, next_lower, next_source_lines = read_item_around(ctx, lower + 1)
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
	list_block.separator_above = row_is_non_blank(ctx, upper - 1)
	list_block.separator_below = row_is_non_blank(ctx, lower + 1)

	list_block.cursor = cursor.to_li_cursor_coords(list_block, { row = cursor_row, col = cursor_col })
	format.fix(list_block.block, list_block.cursor, preamble_len)

	return list_block
end

---Render the list block back into the buffer, and report the row the cursor
---should land on afterwards.
---
---@param list_block ListBlock
---@param new_line_at_cursor? boolean Set to true if the mutation has already
---generated a new row at the cursor, so the writer inserts it rather than
---editing a row that was already there.
---@return integer row
function M.write_list_block(list_block, new_line_at_cursor)
	local cursor_row = cursor.to_absolute_row(list_block)
	local edit = render.compute_edit(list_block, cursor_row, new_line_at_cursor)
	render.write_edit(edit, list_block)

	return list_block.bounds.upper + edit.cursor_row - 1
end

---The text the list layer reads for a row, or nil when the row ends the block.
---
---The list layer owns this policy, not the quote layer: a block spans only the
---rows at the cursor's own quote level, so any other row ends it. Because every
---row inside a block sits at exactly that level, the row's own inner text is
---already the text the list layer should see.
---
---@param ctx QuoteContext
---@param row integer 1-indexed row number
---@return string|nil
function M.read_row(ctx, row)
	if row < ctx.upper or row > ctx.lower then
		return nil
	end

	local quote_line = quote.quote_line(row)
	if quote_line == nil or quote_line.level ~= ctx.level then
		return nil
	end

	return quote_line.inner
end

return M
