local buffer = require("smark.buffer")
local config = require("smark.config")
local list_manipulation = require("smark.list_manipulation")
local quote = require("smark.quote")
local operator = require("smark.operator")

local M = {}
local callback = {}

---Hand the keys back to Neovim to handle, for when smark has no business doing
---the job itself.
---@param keys string
local function feedkeys(keys)
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "ni", false)
end

---Write the block and leave the cursor on the item it was on. Only the insert
---mode callbacks and `o` do this: normal mode leaves the cursor where Neovim
---puts it.
---@param list_block ListBlock
---@param new_line_at_cursor? boolean
local function write_and_keep_cursor(list_block, new_line_at_cursor)
	local row = buffer.write_list_block(list_block, new_line_at_cursor)
	vim.api.nvim_win_set_cursor(0, { row, quote.to_buffer_col(list_block.ctx, list_block.cursor.col) })
end

---Continue a quote line rather than starting a list item, for the callbacks that
---fire outside a list block.
---
---@param honour_col boolean Split at the cursor's column, rather than at the end
---of the row. Insert mode honours it so that splitting a line from inside its own
---quote prefix splits there; `o` does not, because it opens a fresh line below.
---@param start_insert? boolean Leave insert mode behind, as `o` does. Must happen
---before the cursor moves, or the position gets clamped to the last character.
---@return boolean handled False when the row is not inside a quote block
local function continue_quote(honour_col, start_insert)
	local row, col = table.unpack(vim.api.nvim_win_get_cursor(0))
	local handled, cursor_pos = quote.continue_quote_line(row, honour_col and col or nil)

	if not handled then
		return false
	end

	if start_insert then
		vim.cmd("startinsert!")
	end

	vim.api.nvim_win_set_cursor(0, cursor_pos)
	return true
end

---Arm a visual-mode operator when the selection starts inside a list block, and
---fall back to Neovim's own operator otherwise.
---@param operator_name string
---@param fallback? string
---@return string|nil
local function arm_visual_operator(operator_name, fallback)
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		return fallback
	end

	-- The anchor is a buffer row while the block's bounds are virtual, so shift
	-- it into the block's row space before comparing.
	local anchor_row = vim.fn.getpos("v")[2] - (list_block.ctx.vupper - 1)
	if anchor_row < list_block.bounds.upper or anchor_row > list_block.bounds.lower then
		return fallback
	end

	vim.opt.operatorfunc = string.format("v:lua.require'smark.operator'.%s", operator_name)
	return "g@"
end

function M.setup(opts)
	opts = config.resolve(opts)

	vim.api.nvim_create_autocmd("FileType", {
		pattern = { "markdown", "text" },
		callback = function()
			vim.keymap.set("i", "<CR>", callback.insert_newline, { buffer = true })
			vim.keymap.set("i", "<C-t>", callback.insert_indent, { buffer = true })
			vim.keymap.set("i", "<C-d>", callback.insert_unindent, { buffer = true })
			vim.keymap.set("n", ">>", callback.normal_indent, { buffer = true })
			vim.keymap.set("n", "<<", callback.normal_unindent, { buffer = true })
			vim.keymap.set("n", ">", callback.normal_indent_op, { expr = true, buffer = true })
			vim.keymap.set("n", "<", callback.normal_unindent_op, { expr = true, buffer = true })
			vim.keymap.set("n", "o", callback.normal_o, { buffer = true })
			vim.keymap.set("x", ">", callback.visual_indent, { expr = true, buffer = true })
			vim.keymap.set("x", "<", callback.visual_unindent, { expr = true, buffer = true })

			if opts.mappings.format_list then
				vim.keymap.set("n", opts.mappings.format_list, callback.normal_format, { buffer = true })
			end

			if opts.mappings.toggle_ordered then
				vim.keymap.set("n", opts.mappings.toggle_ordered, callback.normal_ordered, { buffer = true })
				vim.keymap.set(
					"x",
					opts.mappings.toggle_ordered,
					callback.visual_ordered,
					{ expr = true, buffer = true }
				)
			end

			if opts.mappings.toggle_completion then
				vim.keymap.set("n", opts.mappings.toggle_completion, callback.normal_completion, { buffer = true })
				vim.keymap.set(
					"x",
					opts.mappings.toggle_completion,
					callback.visual_completion,
					{ expr = true, buffer = true }
				)
			end

			if opts.mappings.toggle_task then
				vim.keymap.set("n", opts.mappings.toggle_task, callback.normal_task, { buffer = true })
				vim.keymap.set("x", opts.mappings.toggle_task, callback.visual_task, { expr = true, buffer = true })
			end
		end,
	})
end

function callback.insert_newline()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		if not continue_quote(true) then
			feedkeys("<CR>")
		end
		return
	end

	local new_line_at_cursor = list_manipulation.apply_insert_newline(list_block.block, list_block.cursor)
	write_and_keep_cursor(list_block, new_line_at_cursor)
end

function callback.insert_indent()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		feedkeys("<C-t>")
		return
	end

	list_manipulation.apply_indent(
		list_block.block,
		list_block.cursor.list_index,
		list_block.cursor.list_index,
		list_block.cursor
	)
	write_and_keep_cursor(list_block)
end

function callback.insert_unindent()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		feedkeys("<C-d>")
		return
	end

	list_manipulation.apply_unindent(
		list_block.block,
		list_block.cursor.list_index,
		list_block.cursor.list_index,
		list_block.cursor
	)
	write_and_keep_cursor(list_block)
end

function callback.normal_indent()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		feedkeys(string.format("%d>>", vim.v.count1))
		return
	end

	local start_index = list_block.cursor.list_index
	local end_index = math.min(#list_block.block, start_index + vim.v.count1 - 1)

	list_manipulation.apply_indent(list_block.block, start_index, end_index)
	buffer.write_list_block(list_block)
end

function callback.normal_unindent()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		feedkeys(string.format("%d<<", vim.v.count1))
		return
	end

	local start_index = list_block.cursor.list_index
	local end_index = math.min(#list_block.block, start_index + vim.v.count1 - 1)

	list_manipulation.apply_unindent(list_block.block, start_index, end_index)
	buffer.write_list_block(list_block)
end

function callback.normal_indent_op()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		return ">"
	end

	operator.set_pending(list_block)
	vim.opt.operatorfunc = "v:lua.require'smark.operator'.normal_indent"
	return "g@"
end

function callback.normal_unindent_op()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		return "<"
	end

	operator.set_pending(list_block)
	vim.opt.operatorfunc = "v:lua.require'smark.operator'.normal_unindent"
	return "g@"
end

function callback.normal_o()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		if not continue_quote(false, true) then
			feedkeys("o")
		end
		return
	end

	list_manipulation.apply_normal_o(list_block.block, list_block.cursor)
	write_and_keep_cursor(list_block, true)
	vim.cmd("startinsert!")
end

function callback.normal_format()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		quote.canonicalize_wide_block(vim.api.nvim_win_get_cursor(0)[1])
		return
	end

	buffer.write_list_block(list_block)
end

function callback.normal_ordered()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		return
	end

	list_manipulation.normal_toggle_ordered(list_block.block, list_block.cursor)
	buffer.write_list_block(list_block)
end

function callback.normal_completion()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		return
	end

	list_manipulation.normal_toggle_completion(list_block.block, list_block.cursor)
	buffer.write_list_block(list_block)
end

function callback.normal_task()
	local list_block = buffer.read_list_block_at_cursor()

	if list_block == nil then
		return
	end

	list_manipulation.normal_toggle_task(list_block.block, list_block.cursor)
	buffer.write_list_block(list_block)
end

function callback.visual_indent()
	return arm_visual_operator("visual_indent", ">")
end

function callback.visual_unindent()
	return arm_visual_operator("visual_unindent", "<")
end

function callback.visual_ordered()
	return arm_visual_operator("visual_toggle_ordered")
end

function callback.visual_completion()
	return arm_visual_operator("visual_toggle_completion")
end

function callback.visual_task()
	return arm_visual_operator("visual_toggle_task")
end

return M
