local quote = require("smark.quote")

local M = {}

---@param cursor_coords CursorCoords
---@param block ListItem[]
---@param bounds TextBlockBounds bounds of list block
---@param ctx QuoteContext
---@return LiCursorCoords
function M.to_li_cursor_coords(cursor_coords, block, bounds, ctx)
	local li_index, content_lnum = M.make_relative_to_containing_li(cursor_coords.row, block, bounds)
	return { list_index = li_index, content_lnum = content_lnum, col = quote.to_inner_col(ctx, cursor_coords.col) }
end

---Compute the index for the list element that occupies the given line number,
---as well as the line number relative to that list item's content that it
---corresponds to. Throws an error if the line number lies outside of the
---bounds.
---
---@param line_num integer 1-indexed line number
---@param block ListItem[]
---@param bounds TextBlockBounds bounds of list block
---@return integer li_index
---@return integer content_lnum
function M.make_relative_to_containing_li(line_num, block, bounds)
	local current_item_bounds = { upper = bounds.upper - 1, lower = bounds.upper - 1 }

	for i, li in ipairs(block) do
		local current_li_num_lines = #li.content
		current_item_bounds.upper = current_item_bounds.lower + 1
		current_item_bounds.lower = current_item_bounds.lower + current_li_num_lines

		if line_num >= current_item_bounds.upper and line_num <= current_item_bounds.lower then
			local content_lnum = line_num - current_item_bounds.upper + 1
			return i, content_lnum
		end
	end

	error(
		string.format(
			"line_num (%d) out of bounds (%d - %d)",
			line_num,
			current_item_bounds.upper,
			current_item_bounds.lower
		)
	)
end

---@param li_cursor_coords LiCursorCoords
---@param block ListItem[]
---@param bounds TextBlockBounds bounds of list block
---@param ctx QuoteContext
---@return CursorCoords
function M.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)
	local row = bounds.upper - 1 + M.get_row_relative_to_bounds(li_cursor_coords, block)
	return {
		row = row,
		col = quote.to_buffer_col(ctx, li_cursor_coords.col),
	}
end

---@param li_cursor_coords LiCursorCoords
---@param block ListItem[]
---@return integer
function M.get_row_relative_to_bounds(li_cursor_coords, block)
	local offset = 0

	for i = 1, li_cursor_coords.list_index do
		local li = block[i]

		if i < li_cursor_coords.list_index then
			offset = offset + #li.content
		else
			offset = offset + li_cursor_coords.content_lnum
		end
	end

	return offset
end

return M
