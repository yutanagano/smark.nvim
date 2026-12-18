local list_item = require("smark.list_item")
local cursor = require("smark.cursor")
local format = require("smark.format")
local quote = require("smark.quote")

if table.unpack == nil then -- compatibility with older Lua
	table.unpack = unpack
end

local M = {
	--Setting controlling multi-line list element detection behaviour, see
	--init.lua.
	multiline_requires_whitespace = false,
}

---@class TextScope
---@field get_line fun(row: integer): string|nil The content of the given
---row as seen by the inner logic, or nil if the row lies outside the scope.
---@field entry_col fun(col: integer): integer Maps a buffer column into the
---content column space used by the inner logic.
---@field exit_col fun(row: integer, col: integer): integer Maps a content
---column back into buffer columns, given the row the cursor will end up on.
---@field write fun(li_block_bounds: TextBlockBounds, read_time_lines: string[], write_time_lines: string[], new_line_numbers: integer[], cursor_coords: CursorCoords, relative_cursor_line_num: integer) Writes
---the drawn block to the buffer, possibly modifying cursor_coords in place.

---Check if the cursor is currently inside of a list block. If it is, then
---return the items below concerning the current list block.
---
---@return TextBlockBounds|nil list_block_bounds Boundaries of containing list
---block, nil if cursor not in list block
---@return ListItem[] list_block Array of list items detected inside the list
---block, including a separating empty line item at the start if appropriate
---(such an item is inserted if it is necessary to secure empty space between a
---preceding non-list paragraph)
---@return string[] read_time_lines Array of strings representing the original
---block content, line by line
---@return LiCursorCoords li_cursor_coords The current cursor coordinates,
---specified semantically relative to the list items. An empty table if cursor
---is not inside a list block.
---@return boolean to_put_separator_at_start A flag that will be set to true if
---the line preceding the list block is a normal paragraph and an empty
---separator line should be added above the list block to separate the two.
---@return boolean to_put_separator_at_end A similar flag to above, but for the
---line immediately following the list block.
---@return TextScope scope The scope the list block was read through. Pass it
---to cursor.to_absolute_cursor_coords and buffer.draw_list_items.
function M.get_list_block_around_cursor()
	local cursor_row, cursor_col = table.unpack(vim.api.nvim_win_get_cursor(0))
	local cursor_coords = { row = cursor_row, col = cursor_col }
	local scope = quote.get_scope(cursor_coords.row) or M.make_plain_scope()
	local li, li_bounds, li_read_time_lines, read_time_preamble_len = M.scan_text_around_line(cursor_coords.row, scope)

	if li == nil then
		return nil, {}, {}, {}, false, false, scope
	end

	local li_block_bounds = { upper = li_bounds.upper, lower = li_bounds.lower }
	local li_block = { li }
	local read_time_lines = li_read_time_lines
	local to_put_separator_at_start = false
	local to_put_separator_at_end = false

	while li_block_bounds.upper > 1 do
		li, li_bounds, li_read_time_lines = M.scan_text_around_line(li_block_bounds.upper - 1, scope)

		if li == nil then
			if li_read_time_lines[#li_read_time_lines] ~= "" then
				to_put_separator_at_start = true
			end
			break
		end

		li_block_bounds.upper = li_bounds.upper
		table.insert(li_block, 1, li)
		for i, line in ipairs(li_read_time_lines) do
			table.insert(read_time_lines, i, line)
		end
	end

	local buf_line_count = vim.api.nvim_buf_line_count(0)
	while li_block_bounds.lower < buf_line_count do
		li, li_bounds, li_read_time_lines = M.scan_text_around_line(li_block_bounds.lower + 1, scope)

		if li == nil then
			if li_read_time_lines[1] ~= "" then
				to_put_separator_at_end = true
			end
			break
		end

		li_block_bounds.lower = li_bounds.lower
		table.insert(li_block, li)
		for i = 1, #li_read_time_lines do
			table.insert(read_time_lines, li_read_time_lines[i])
		end
	end

	local li_cursor_coords = cursor.to_li_cursor_coords(cursor_coords, li_block, li_block_bounds, scope)

	format.fix(li_block, li_cursor_coords, read_time_preamble_len)

	return li_block_bounds,
		li_block,
		read_time_lines,
		li_cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		scope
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
---@param scope TextScope
---@return ListItem|nil li Nil if line is not inside list item
---@return TextBlockBounds block_bounds Bounds of the text contiguous from line
---number line_num (until at either end there is an empty line or the start of
---a list item). This is well-defined regardless of whether that block of text
---qualifies as a list item or not.
---@return string[] read_time_lines Original buffer text representing the lines
---of the contiguous block of text.
---@return integer read_time_preamble_len The original number of characters
---before the content begins on line_num. This is always well-defined.
function M.scan_text_around_line(line_num, scope)
	local buf_line_count = vim.api.nvim_buf_line_count(0)
	local bounds = { upper = line_num, lower = line_num }
	local raw_line = scope.get_line(line_num)

	if raw_line == nil then
		return nil, bounds, { "" }, 0
	end

	local li_shell, content_line, cursor_line_preamble_len = M.pattern_match_line(raw_line)

	if li_shell == nil and M.line_confirmed_not_in_li(content_line, cursor_line_preamble_len) then
		return nil, bounds, { raw_line }, cursor_line_preamble_len
	end

	local li = li_shell
	local content = { content_line }
	local read_time_lines = { raw_line }
	local current_line_preamble_len = 0

	if li == nil then
		for current_lnum = line_num - 1, 1, -1 do
			raw_line = scope.get_line(current_lnum)

			if raw_line == nil then
				bounds.upper = current_lnum + 1
				break
			end

			li_shell, content_line, current_line_preamble_len = M.pattern_match_line(raw_line)

			if M.line_confirmed_not_in_li(content_line, current_line_preamble_len) then
				bounds.upper = current_lnum + 1
				break
			end

			table.insert(content, 1, content_line)
			table.insert(read_time_lines, 1, raw_line)

			if li_shell ~= nil then
				li = li_shell
				bounds.upper = current_lnum
				break
			end
		end
	end

	for current_lnum = line_num + 1, buf_line_count do
		raw_line = scope.get_line(current_lnum)

		if raw_line == nil then
			bounds.lower = current_lnum - 1
			break
		end

		li_shell, content_line, current_line_preamble_len = M.pattern_match_line(raw_line)

		if M.line_confirmed_not_in_li(content_line, current_line_preamble_len) or li_shell ~= nil then
			bounds.lower = current_lnum - 1
			break
		end

		table.insert(content, content_line)
		table.insert(read_time_lines, raw_line)

		if current_lnum == buf_line_count then
			bounds.lower = current_lnum
		end
	end

	if li == nil then
		return nil, bounds, read_time_lines, cursor_line_preamble_len
	end

	li.content = content

	return li, bounds, read_time_lines, cursor_line_preamble_len
end

---@param text string Text of line to pattern match
---@return table|nil list_item_shell Table containing incomplete definition of
---list element if current line looks like a list element root. Nil otherwise.
---@return string content_line Content detected in line (excludes any preamble
---/ whitespace). This is always well-defined.
---@return integer read_time_preamble_len Number of characters before the
---content begins. This is always well-defined.
function M.pattern_match_line(text)
	local pattern = "^((%s*)%d+[%.%)]%s+)(.*)"
	local is_ordered = true
	local preamble, indent, content_line = string.match(text, pattern)

	if preamble == nil then
		pattern = "^((%s*)[%-%*%+]%s+)(.*)"
		is_ordered = false
		preamble, indent, content_line = string.match(text, pattern)
	end

	if preamble == nil then
		pattern = "^(%s*)(.*)"
		preamble, content_line = string.match(text, pattern)
		return nil, content_line, string.len(preamble)
	end

	local read_time_preamble_len = string.len(preamble)
	local is_task, is_completed, corrected_content, corrected_preamble_len = M.pattern_match_task_root(text)
	if is_task then
		read_time_preamble_len = corrected_preamble_len
		content_line = corrected_content
	end

	local list_item_shell = {
		indent_rules = {
			{
				is_ordered = is_ordered,
				num_spaces = string.len(indent),
			},
		},
		is_task = is_task,
		is_completed = is_completed,
		index = 1,
	}

	return list_item_shell, content_line, read_time_preamble_len
end

---@param text string Text of line to parse
---@return boolean is_task
---@return boolean is_completed
---@return string content_line Detected content in line, removing preable / preceding whitespace
---@return integer read_time_preamble_len Number of characters until content begins
function M.pattern_match_task_root(text)
	local pattern = "^(%s*%-?%d*%.?%s%s?%s?%s?%[([%sxX])%]%s+)(.*)"
	local preamble, completion, content_line = string.match(text, pattern)

	if preamble == nil then
		return false, false, "", 0
	end

	local is_completed = completion == "x" or completion == "X"

	return true, is_completed, content_line, string.len(preamble)
end

---Note that the behaviour of this function depends on the module setting
---multiline_requires_whitespace.
---
---@param content_line string
---@param preamble_len integer
---@return boolean in_li True if line is definitely not part of list item.
function M.line_confirmed_not_in_li(content_line, preamble_len)
	if M.multiline_requires_whitespace then
		return preamble_len == 0
	end

	return content_line == ""
end

---Compute the string representations of the list block as they should appear
---in the buffer, along with the positions at which new lines are inserted.
---
---@param li_block ListItem[] List block to draw to buffer
---@param read_time_lines string[] Array containing original text contents of
---list block
---@param li_block_bounds TextBlockBounds Bounds on list block
---@param cursor_coords CursorCoords Absolute coordinates of cursor
---@param to_put_separator_at_start boolean Set to true if an empty line should
---be inserted at the beginning to separate the list block from other contents
---above.
---@param to_put_separator_at_end boolean Similar to above, but for the end.
---@param new_line_at_cursor boolean Set to true if new line has explicitly
---been generated at the cursor
---@return string[] write_time_lines String representations of the list block
---as they should appear in the buffer.
---@return integer[] new_line_numbers Indices into write_time_lines at which
---new lines are inserted.
---@return integer relative_cursor_line_num The row of the cursor relative to
---the drawn block.
function M.compute_drawn_lines(
	li_block,
	read_time_lines,
	li_block_bounds,
	cursor_coords,
	to_put_separator_at_start,
	to_put_separator_at_end,
	new_line_at_cursor
)
	local relative_cursor_line_num = cursor_coords.row - li_block_bounds.upper + 1
	local new_line_numbers = {}

	local current_line_index = 1
	local write_time_lines = {}
	if to_put_separator_at_start then
		table.insert(write_time_lines, "")
		table.insert(new_line_numbers, 1)
		relative_cursor_line_num = relative_cursor_line_num + 1
		current_line_index = 2
	end

	local preceding_item_type = list_item.li_type.EMPTY
	for _, li in ipairs(li_block) do
		local li_as_strings = list_item.to_lines(li)
		local current_item_type = list_item.get_list_type(li)

		if
			preceding_item_type ~= list_item.li_type.EMPTY
			and current_item_type ~= list_item.li_type.EMPTY
			and preceding_item_type ~= current_item_type
		then
			table.insert(write_time_lines, "")
			table.insert(new_line_numbers, current_line_index)
			if relative_cursor_line_num >= current_line_index then
				relative_cursor_line_num = relative_cursor_line_num + 1
			end
			current_line_index = current_line_index + 1
		end

		for _, s in ipairs(li_as_strings) do
			table.insert(write_time_lines, s)
			current_line_index = current_line_index + 1
		end

		preceding_item_type = current_item_type
	end

	if to_put_separator_at_end then
		table.insert(write_time_lines, "")
		table.insert(new_line_numbers, current_line_index)
	end

	if new_line_at_cursor then
		table.insert(new_line_numbers, relative_cursor_line_num)
	end

	return write_time_lines, new_line_numbers, relative_cursor_line_num
end

---Draw out string representations of list items in li_array between the lines
---specified by bounds. Also may modify cursor_coords in place (move it down
---some rows) if new seaparator lines are written above it.
---
---@param li_block ListItem[] List block to draw to buffer
---@param read_time_lines string[] Array containing original text contents of
---list block
---@param li_block_bounds TextBlockBounds Bounds on list block
---@param cursor_coords CursorCoords Absolute coordinates of cursor
---@param to_put_separator_at_start boolean Set to true if an empty line should
---be inserted at the beginning to separate the list block from other contents
---above.
---@param to_put_separator_at_end boolean Similar to above, but for the end.
---@param new_line_at_cursor boolean Set to true if new line has explicitly
---been generated at the cursor
---@param scope TextScope Scope to write the drawn block through.
function M.draw_list_items(
	li_block,
	read_time_lines,
	li_block_bounds,
	cursor_coords,
	to_put_separator_at_start,
	to_put_separator_at_end,
	new_line_at_cursor,
	scope
)
	local write_time_lines, new_line_numbers, relative_cursor_line_num = M.compute_drawn_lines(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		new_line_at_cursor
	)

	scope.write(
		li_block_bounds,
		read_time_lines,
		write_time_lines,
		new_line_numbers,
		cursor_coords,
		relative_cursor_line_num
	)
end

---@return TextScope
function M.make_plain_scope()
	return {
		get_line = function(row)
			local buf_line_count = vim.api.nvim_buf_line_count(0)
			if row < 1 or row > buf_line_count then
				return nil
			end
			return vim.api.nvim_buf_get_lines(0, row - 1, row, true)[1]
		end,
		entry_col = function(col)
			return col
		end,
		exit_col = function(row, col)
			return col
		end,
		write = function(
			li_block_bounds,
			read_time_lines,
			write_time_lines,
			new_line_numbers,
			cursor_coords,
			relative_cursor_line_num
		)
			if #write_time_lines == #read_time_lines then
				for line_index, s in ipairs(write_time_lines) do
					local absolute_ln = li_block_bounds.upper + line_index - 1
					if read_time_lines[line_index] ~= s then
						vim.api.nvim_buf_set_lines(0, absolute_ln - 1, absolute_ln, true, { s })
					end
				end
				return
			end

			table.sort(new_line_numbers, function(a, b)
				return a > b
			end)
			local read_time_line_index = 1

			for i, s in ipairs(write_time_lines) do
				local absolute_ln = li_block_bounds.upper + i - 1

				if i == new_line_numbers[#new_line_numbers] then
					vim.api.nvim_buf_set_lines(0, absolute_ln - 1, absolute_ln - 1, true, { s })
					table.remove(new_line_numbers)
				else
					if read_time_lines[read_time_line_index] ~= s then
						vim.api.nvim_buf_set_lines(0, absolute_ln - 1, absolute_ln, true, { s })
					end
					read_time_line_index = read_time_line_index + 1
				end
			end

			cursor_coords.row = relative_cursor_line_num + li_block_bounds.upper - 1
		end,
	}
end

return M
