local cursor = require("smark.cursor")
local format = require("smark.format")
local parse = require("smark.parse")
local quote = require("smark.quote")
local render = require("smark.render")

local M = {}

---Check if the cursor is currently inside of a list block. If it is, then
---return the items below concerning the current list block.
---
---@return TextBlockBounds|nil list_block_bounds Boundaries of containing list
---block, nil if cursor not in list block
---@return ListItem[] list_block Array of list items detected inside the list
---block, including a separating empty line item at the start if appropriate
---(such an item is inserted if it is necessary to secure empty space between a
---preceding non-list paragraph)
---@return string[] source_lines Array of strings representing the original
---block content, line by line
---@return LiCursorCoords li_cursor_coords The current cursor coordinates,
---specified semantically relative to the list items. An empty table if cursor
---is not inside a list block.
---@return boolean to_put_separator_at_start A flag that will be set to true if
---the line preceding the list block is a normal paragraph and an empty
---separator line should be added above the list block to separate the two.
---@return boolean to_put_separator_at_end A similar flag to above, but for the
---line immediately following the list block.
---@return QuoteContext ctx The quote block the list block was read through.
---Pass it to cursor.to_absolute_cursor_coords and buffer.draw_list_items.
function M.get_list_block_around_cursor()
	local cursor_row, cursor_col = table.unpack(vim.api.nvim_win_get_cursor(0))
	local cursor_coords = { row = cursor_row, col = cursor_col }
	local ctx = quote.at_cursor(cursor_coords.row, cursor_coords.col)
	local li, item_bounds, item_source_lines, original_preamble_len = M.scan_text_around_line(cursor_coords.row, ctx)

	if li == nil then
		return nil, {}, {}, {}, false, false, ctx
	end

	local bounds = { upper = item_bounds.upper, lower = item_bounds.lower }
	local block = { li }
	local source_lines = item_source_lines
	local to_put_separator_at_start = false
	local to_put_separator_at_end = false

	while bounds.upper > 1 do
		li, item_bounds, item_source_lines = M.scan_text_around_line(bounds.upper - 1, ctx)

		if li == nil then
			if item_source_lines[#item_source_lines] ~= "" then
				to_put_separator_at_start = true
			end
			break
		end

		bounds.upper = item_bounds.upper
		table.insert(block, 1, li)
		for i, line in ipairs(item_source_lines) do
			table.insert(source_lines, i, line)
		end
	end

	local buf_line_count = vim.api.nvim_buf_line_count(0)
	while bounds.lower < buf_line_count do
		li, item_bounds, item_source_lines = M.scan_text_around_line(bounds.lower + 1, ctx)

		if li == nil then
			if item_source_lines[1] ~= "" then
				to_put_separator_at_end = true
			end
			break
		end

		bounds.lower = item_bounds.lower
		table.insert(block, li)
		for i = 1, #item_source_lines do
			table.insert(source_lines, item_source_lines[i])
		end
	end

	local li_cursor_coords = cursor.to_li_cursor_coords(cursor_coords, block, bounds, ctx)

	format.fix(block, li_cursor_coords, original_preamble_len)

	return bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx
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

	local quote_line = ctx.line(row)
	if quote_line == nil or quote_line.level ~= ctx.level then
		return nil
	end

	return quote_line.inner
end

---Scan current buffer (0) text around the given line number, and if this text
---is part of a list item, parse the list item and return, along with bounds
---and other info.
---
---IMPORTANT: Note that the returned list item will not yet be fully defined,
---since we are not yet fully certain about the indent rules of the list item
---(e.g. we do not know if the list item is preceded by a parent level with a
---certain indent rule)
---
---@param line_num integer 1-indexed line number to scan from
---@param ctx QuoteContext
---@return ListItem|nil li Nil if line is not inside list item
---@return TextBlockBounds block_bounds Bounds of the text contiguous from line
---number line_num (until at either end there is an empty line or the start of
---a list item). This is well-defined regardless of whether that block of text
---qualifies as a list item or not.
---@return string[] source_lines Original buffer text representing the lines
---of the contiguous block of text.
---@return integer original_preamble_len The original number of characters
---before the content begins on line_num. This is always well-defined.
function M.scan_text_around_line(line_num, ctx)
	local buf_line_count = vim.api.nvim_buf_line_count(0)
	local bounds = { upper = line_num, lower = line_num }
	local raw_line = M.read_row(ctx, line_num)

	if raw_line == nil then
		return nil, bounds, { "" }, 0
	end

	local li_shell, content_line, cursor_line_preamble_len = parse.pattern_match_line(raw_line)

	if li_shell == nil and parse.line_confirmed_not_in_li(content_line, cursor_line_preamble_len) then
		return nil, bounds, { raw_line }, cursor_line_preamble_len
	end

	local li = li_shell
	local content = { content_line }
	local source_lines = { raw_line }
	local current_line_preamble_len = 0

	if li == nil then
		for current_lnum = line_num - 1, 1, -1 do
			raw_line = M.read_row(ctx, current_lnum)

			if raw_line == nil then
				bounds.upper = current_lnum + 1
				break
			end

			li_shell, content_line, current_line_preamble_len = parse.pattern_match_line(raw_line)

			if parse.line_confirmed_not_in_li(content_line, current_line_preamble_len) then
				bounds.upper = current_lnum + 1
				break
			end

			table.insert(content, 1, content_line)
			table.insert(source_lines, 1, raw_line)

			if li_shell ~= nil then
				li = li_shell
				bounds.upper = current_lnum
				break
			end
		end
	end

	for current_lnum = line_num + 1, buf_line_count do
		raw_line = M.read_row(ctx, current_lnum)

		if raw_line == nil then
			bounds.lower = current_lnum - 1
			break
		end

		li_shell, content_line, current_line_preamble_len = parse.pattern_match_line(raw_line)

		if parse.line_confirmed_not_in_li(content_line, current_line_preamble_len) or li_shell ~= nil then
			bounds.lower = current_lnum - 1
			break
		end

		table.insert(content, content_line)
		table.insert(source_lines, raw_line)

		if current_lnum == buf_line_count then
			bounds.lower = current_lnum
		end
	end

	if li == nil then
		return nil, bounds, source_lines, cursor_line_preamble_len
	end

	li.content = content

	return li, bounds, source_lines, cursor_line_preamble_len
end

---Write the list block back to the buffer.
---
---@param block ListItem[] List block to draw to buffer
---@param source_lines string[] Array containing original text contents of
---list block
---@param bounds TextBlockBounds Bounds on list block
---@param cursor_row integer Absolute row of the cursor, before the edit
---@param to_put_separator_at_start boolean Set to true if an empty line should
---be inserted at the beginning to separate the list block from other contents
---above.
---@param to_put_separator_at_end boolean Similar to above, but for the end.
---@param new_line_at_cursor boolean Set to true if new line has explicitly
---been generated at the cursor
---@param ctx QuoteContext Quote block the list block belongs to.
---@return integer cursor_row Absolute row of the cursor after the edit
function M.draw_list_items(
	block,
	source_lines,
	bounds,
	cursor_row,
	to_put_separator_at_start,
	to_put_separator_at_end,
	new_line_at_cursor,
	ctx
)
	local edit = render.compute_drawn_block(
		block,
		bounds,
		cursor_row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		new_line_at_cursor
	)

	render.write_edit(edit, bounds, source_lines, ctx)

	return bounds.upper + edit.cursor_row - 1
end

return M
