local config = require("smark.config")

local M = {}

---@param text string Text of line to pattern match
---@return table|nil list_item_shell Table containing incomplete definition of
---list element if current line looks like a list element root. Nil otherwise.
---@return string content_line Content detected in line (excludes any preamble
---/ whitespace). This is always well-defined.
---@return integer original_preamble_len Number of characters before the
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

	local original_preamble_len = string.len(preamble)
	local is_task, is_completed, corrected_content, corrected_preamble_len = M.pattern_match_task_root(text)
	if is_task then
		original_preamble_len = corrected_preamble_len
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

	return list_item_shell, content_line, original_preamble_len
end

---@param text string Text of line to parse
---@return boolean is_task
---@return boolean is_completed
---@return string content_line Detected content in line, removing preable / preceding whitespace
---@return integer original_preamble_len Number of characters until content begins
function M.pattern_match_task_root(text)
	local pattern = "^(%s*%-?%d*%.?%s%s?%s?%s?%[([%sxX])%]%s+)(.*)"
	local preamble, completion, content_line = string.match(text, pattern)

	if preamble == nil then
		return false, false, "", 0
	end

	local is_completed = completion == "x" or completion == "X"

	return true, is_completed, content_line, string.len(preamble)
end

---Note that the behaviour of this function depends on the configured
---multiline_requires_whitespace.
---
---@param content_line string
---@param preamble_len integer
---@return boolean not_in_li True if line is definitely not part of list item.
function M.line_confirmed_not_in_li(content_line, preamble_len)
	if config.current.multiline_requires_whitespace then
		return preamble_len == 0
	end

	return content_line == ""
end

return M
