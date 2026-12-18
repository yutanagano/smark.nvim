local list_item = require("smark.list_item")
local quote = require("smark.quote")

local M = {}

---Render the list block as the edit that puts it back into the buffer.
---
---@param block ListItem[] List block to draw to buffer
---@param bounds TextBlockBounds Bounds on list block
---@param cursor_row integer Absolute row of the cursor, before the edit
---@param to_put_separator_at_start boolean Set to true if an empty line should
---be inserted at the beginning to separate the list block from other contents
---above.
---@param to_put_separator_at_end boolean Similar to above, but for the end.
---@param new_line_at_cursor boolean Set to true if new line has explicitly
---been generated at the cursor
---@return TextEdit edit
function M.compute_drawn_block(
	block,
	bounds,
	cursor_row,
	to_put_separator_at_start,
	to_put_separator_at_end,
	new_line_at_cursor
)
	local edit = {
		upper = bounds.upper,
		lines = {},
		insert_rows = {},
		cursor_row = cursor_row - bounds.upper + 1,
	}

	if to_put_separator_at_start then
		table.insert(edit.lines, "")
		table.insert(edit.insert_rows, 1)
		edit.cursor_row = edit.cursor_row + 1
	end

	local preceding_item_type = list_item.li_type.EMPTY
	for _, li in ipairs(block) do
		local current_item_type = list_item.get_list_type(li)

		if
			preceding_item_type ~= list_item.li_type.EMPTY
			and current_item_type ~= list_item.li_type.EMPTY
			and preceding_item_type ~= current_item_type
		then
			local separator_row = #edit.lines + 1
			table.insert(edit.lines, "")
			table.insert(edit.insert_rows, separator_row)
			if edit.cursor_row >= separator_row then
				edit.cursor_row = edit.cursor_row + 1
			end
		end

		for _, s in ipairs(list_item.to_lines(li)) do
			table.insert(edit.lines, s)
		end

		preceding_item_type = current_item_type
	end

	if to_put_separator_at_end then
		table.insert(edit.lines, "")
		table.insert(edit.insert_rows, #edit.lines)
	end

	if new_line_at_cursor then
		table.insert(edit.insert_rows, edit.cursor_row)
	end

	return edit
end

---Write a computed edit to the buffer. A quoted block is replaced whole, because
---the quote layer canonicalises every row around the list block as well. A plain
---block is rewritten row by row, touching only the rows that actually changed.
---
---@param edit TextEdit
---@param bounds TextBlockBounds Bounds of the list block
---@param source_lines string[] Original buffer text of the list block
---@param ctx QuoteContext
function M.write_edit(edit, bounds, source_lines, ctx)
	if ctx.level ~= 0 then
		vim.api.nvim_buf_set_lines(0, ctx.upper - 1, ctx.lower, false, quote.render_quote_block(ctx, edit, bounds))
		return
	end

	if #edit.lines == #source_lines then
		for line_index, s in ipairs(edit.lines) do
			local absolute_ln = bounds.upper + line_index - 1
			if source_lines[line_index] ~= s then
				vim.api.nvim_buf_set_lines(0, absolute_ln - 1, absolute_ln, true, { s })
			end
		end
		return
	end

	table.sort(edit.insert_rows, function(a, b)
		return a > b
	end)
	local read_time_line_index = 1

	for i, s in ipairs(edit.lines) do
		local absolute_ln = bounds.upper + i - 1

		if i == edit.insert_rows[#edit.insert_rows] then
			vim.api.nvim_buf_set_lines(0, absolute_ln - 1, absolute_ln - 1, true, { s })
			table.remove(edit.insert_rows)
		else
			if source_lines[read_time_line_index] ~= s then
				vim.api.nvim_buf_set_lines(0, absolute_ln - 1, absolute_ln, true, { s })
			end
			read_time_line_index = read_time_line_index + 1
		end
	end
end

return M
