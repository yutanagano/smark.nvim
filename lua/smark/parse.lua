local config = require("smark.config")

local M = {}

---The checkbox GitHub-flavoured Markdown puts between a list marker and its
---content. Matching it against the text *after* the marker, rather than
---re-deriving a marker of its own, keeps the marker rules in one place — which is
---what let `* [x]` and `10) [x]` silently fail to be tasks.
---
---Declared ahead of its caller because Lua resolves it as an upvalue.
---@param preamble string The marker, its indent, and the space after it
---@param content_line string The text following the marker
---@return boolean is_task
---@return boolean is_completed
---@return string content_line The content after the checkbox
---@return integer preamble_len The marker plus the checkbox
local function split_task_checkbox(preamble, content_line)
	local checkbox, rest = content_line:match("^(%[[ xX]%]%s+)(.*)")

	if checkbox == nil then
		return false, false, content_line, string.len(preamble)
	end

	local completion_char = checkbox:sub(2, 2)
	local is_completed = completion_char == "x" or completion_char == "X"

	return true, is_completed, rest, string.len(preamble) + #checkbox
end

---@param text string Text of line to pattern match
---@return ListItem|nil list_item_shell Table containing incomplete definition of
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
	local is_task, is_completed, task_content, task_preamble_len = split_task_checkbox(preamble, content_line)

	if is_task then
		content_line = task_content
		original_preamble_len = task_preamble_len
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
	}

	return list_item_shell, content_line, original_preamble_len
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
