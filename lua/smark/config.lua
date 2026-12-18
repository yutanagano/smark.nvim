local defaults = {
	--Keymapping settings for list action commands.
	--Set to false to disable.
	mappings = {
		--Format the current list block to be clean / correct.
		format_list = "<leader>lf",
		--Switch between ordered / unordered list types.
		toggle_ordered = "<leader>lo",
		--Toggle the completion status of a task list item.
		toggle_completion = "<leader>lx",
		--Toggle between plain and task list items.
		toggle_task = "<leader>lt",
	},

	--Following the starting line of a list item, only contiguous lines that
	--start with at least one whitespace character can be considered as part of
	--a multi-line list item.
	multiline_requires_whitespace = false,
}

local M = {
	-- The live configuration. Replaced wholesale by `resolve`, rather than
	-- merged into, so that calling setup twice does not carry over options the
	-- second call did not mention.
	current = vim.deepcopy(defaults),
}

---Merge user options over the defaults and make the result live.
---
---@param opts table|nil User options
---@return table opts The resolved configuration
function M.resolve(opts)
	M.current = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
	return M.current
end

return M
