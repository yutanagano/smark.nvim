local quote = require("smark.quote")

local M = {}

---Locate the cursor inside a list block and report it relative to the items.
---@param list_block ListBlock
---@param cursor_coords CursorCoords
---@return LiCursorCoords
function M.to_li_cursor_coords(list_block, cursor_coords)
	local li_index, content_lnum = M.make_relative_to_containing_li(cursor_coords.row, list_block)
	return {
		list_index = li_index,
		content_lnum = content_lnum,
		col = quote.to_inner_col(list_block.ctx, cursor_coords.col),
	}
end

---Compute the index for the list element that occupies the given line number,
---as well as the line number relative to that list item's content that it
---corresponds to. Throws an error if the line number lies outside of the
---bounds.
---
---@param line_num integer 1-indexed line number
---@param list_block ListBlock
---@return integer li_index
---@return integer content_lnum
function M.make_relative_to_containing_li(line_num, list_block)
	local block = list_block.block
	local bounds = list_block.bounds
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

---@param list_block ListBlock
---@return integer row Absolute row of the cursor, before any edit
function M.to_absolute_row(list_block)
	return list_block.bounds.upper - 1 + M.get_row_relative_to_bounds(list_block.cursor, list_block.block)
end

---@param li_cursor_coords LiCursorCoords
---@param block ListItem[]
---@return integer
function M.get_row_relative_to_bounds(li_cursor_coords, block)
	local offset = li_cursor_coords.content_lnum

	for i = 1, li_cursor_coords.list_index - 1 do
		offset = offset + #block[i].content
	end

	return offset
end

return M
