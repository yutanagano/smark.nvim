local M = {}

---Width of an item's own marker: its indent, its number, and the marker
---character. Stops short of the space that separates the marker from the
---content, which is why a child's nested indent comes out the same whether its
---parent is a task item or not.
---
---Declared ahead of its callers because Lua resolves it as an upvalue.
---@param li ListItem
---@return integer
local function marker_width(li)
	local indent_rule = li.indent_rules[#li.indent_rules]
	local marker_len = 1

	if indent_rule.is_ordered then
		marker_len = string.len(tostring(li.position_number)) + 1
	end

	return indent_rule.num_spaces + marker_len
end

---@param li ListItem
---@return integer preamble_len Number of characters until start of contents
function M.get_preamble_length(li)
	if #li.indent_rules == 0 then
		return 0
	end

	return marker_width(li) + (li.is_task and 5 or 1)
end

---@param li ListItem
---@return integer ispaces The number of spaces required to be at the indent level corresponding to li's child
function M.get_nested_indent_spaces(li)
	if #li.indent_rules == 0 then
		return 0
	end

	return marker_width(li) + 1
end

---@param li ListItem
---@return string[] lines Array of strings corresponding to the lines of text rendering out the list item
function M.to_lines(li)
	if #li.indent_rules == 0 then
		return li.content
	end

	local marker, buffer

	if li.indent_rules[#li.indent_rules].is_ordered then
		marker = tostring(li.position_number) .. "."
	else
		marker = "-"
	end

	if li.is_task then
		if li.is_completed then
			buffer = " [x] "
		else
			buffer = " [ ] "
		end
	else
		buffer = " "
	end

	local preamble = string.rep(" ", li.indent_rules[#li.indent_rules].num_spaces) .. marker .. buffer

	local lines = {}
	for i, content_line in ipairs(li.content) do
		if i == 1 then
			content_line = preamble .. content_line
		else
			content_line = string.rep(" ", string.len(preamble)) .. content_line
		end
		table.insert(lines, content_line)
	end

	return lines
end

---@param li ListItem
---@return ListItem new List item with same specs as li except with empty content, and set as uncompleted
function M.get_empty_like(li)
	local indent_rules = {}

	for i, rules in ipairs(li.indent_rules) do
		indent_rules[i] = {
			is_ordered = rules.is_ordered,
			num_spaces = rules.num_spaces,
		}
	end

	return {
		indent_rules = indent_rules,
		is_task = li.is_task,
		is_completed = false,
		position_number = 1,
		content = { "" },
	}
end

---Characters of the cursor's own content line that lie to the left of the
---cursor, or nil when the cursor sits in the item's marker rather than in its
---content. A cursor in the marker takes the whole line with it: the marker it
---was standing on is not what is being split.
---
---Declared ahead of its callers because Lua resolves it as an upvalue.
---@param li ListItem
---@param li_cursor_coords LiCursorCoords
---@return integer|nil
local function split_offset(li, li_cursor_coords)
	if li_cursor_coords.col <= M.get_preamble_length(li) then
		return nil
	end

	return li_cursor_coords.col - M.get_preamble_length(li)
end

---@param li ListItem
---@param li_cursor_coords LiCursorCoords
---@return string[] content_after_cursor The portion of li's content that lies after the cursor
function M.get_content_after_cursor(li, li_cursor_coords)
	local content_after_cursor = { table.unpack(li.content, li_cursor_coords.content_lnum + 1, #li.content) }

	local cursor_line = li.content[li_cursor_coords.content_lnum]
	local offset = split_offset(li, li_cursor_coords)

	if offset ~= nil then
		cursor_line = string.sub(cursor_line, offset + 1)
	end

	-- A cursor at the very end of its line leaves an empty remainder, which is
	-- the same as no remainder at all.
	if cursor_line ~= "" then
		table.insert(content_after_cursor, 1, cursor_line)
	end

	if #content_after_cursor == 0 then
		content_after_cursor = { "" }
	end

	return content_after_cursor
end

---Modify a list item's contents, truncating any content that lies after the
---cursor.
---
---@param li ListItem
---@param li_cursor_coords LiCursorCoords
function M.truncate_content_at_cursor(li, li_cursor_coords)
	local content_before_cursor = { table.unpack(li.content, 1, li_cursor_coords.content_lnum - 1) }

	local offset = split_offset(li, li_cursor_coords)
	if offset ~= nil then
		table.insert(content_before_cursor, string.sub(li.content[li_cursor_coords.content_lnum], 1, offset))
	end

	if #content_before_cursor == 0 then
		content_before_cursor = { "" }
	end

	li.content = content_before_cursor
end

---@param li ListItem
---@return boolean
function M.content_is_empty(li)
	return #li.content == 1 and li.content[1] == ""
end

---@param li ListItem
---@return boolean
function M.content_ends_in_colon(li)
	return string.sub(li.content[#li.content], -1) == ":"
end

---@enum li_type
M.li_type = {
	LIST_ITEM = 0,
	PARAGRAPH = 1,
	EMPTY = 2,
}

---@param li ListItem
---@return li_type
function M.get_list_type(li)
	if #li.indent_rules == 0 then
		if M.content_is_empty(li) then
			return M.li_type.EMPTY
		end
		return M.li_type.PARAGRAPH
	end
	return M.li_type.LIST_ITEM
end

return M
