local buffer = require("smark.buffer")
local cursor = require("smark.cursor")
local list_manipulation = require("smark.list_manipulation")
local quote = require("smark.quote")
local operator = require("smark.operator")

local M = {}
local callback = {}

function M.setup(opts)
	local default_opts = {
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

	opts = vim.tbl_deep_extend("force", default_opts, opts or {})

	buffer.multiline_requires_whitespace = opts.multiline_requires_whitespace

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
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		local row, col = unpack(vim.api.nvim_win_get_cursor(0))
		local handled, cursor_pos = quote.continue_quote_line(row, col)
		if handled then
			vim.api.nvim_win_set_cursor(0, cursor_pos)
			return
		end

		local newline = vim.api.nvim_replace_termcodes("<CR>", true, false, true)
		vim.api.nvim_feedkeys(newline, "ni", false)
		return
	end

	local new_line_at_cursor = list_manipulation.apply_insert_newline(li_block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		new_line_at_cursor,
		scope
	)
	vim.api.nvim_win_set_cursor(0, { cursor_coords.row, cursor_coords.col })
end

function callback.insert_indent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		local ctrl_t = vim.api.nvim_replace_termcodes("<C-t>", true, false, true)
		vim.api.nvim_feedkeys(ctrl_t, "ni", false)
		return
	end

	list_manipulation.apply_indent(li_block, li_cursor_coords.list_index, li_cursor_coords.list_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
	vim.api.nvim_win_set_cursor(0, { cursor_coords.row, cursor_coords.col })
end

function callback.insert_unindent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		local ctrl_d = vim.api.nvim_replace_termcodes("<C-d>", true, false, true)
		vim.api.nvim_feedkeys(ctrl_d, "ni", false)
		return
	end

	list_manipulation.apply_unindent(
		li_block,
		li_cursor_coords.list_index,
		li_cursor_coords.list_index,
		li_cursor_coords
	)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
	vim.api.nvim_win_set_cursor(0, { cursor_coords.row, cursor_coords.col })
end

function callback.normal_indent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		local indent = vim.api.nvim_replace_termcodes(string.format("%d>>", vim.v.count1), true, false, true)
		vim.api.nvim_feedkeys(indent, "ni", false)
		return
	end

	local start_index = li_cursor_coords.list_index
	local end_index = math.min(#li_block, start_index + vim.v.count1 - 1)

	list_manipulation.apply_indent(li_block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function callback.normal_unindent()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		local unindent = vim.api.nvim_replace_termcodes(string.format("%d<<", vim.v.count1), true, false, true)
		vim.api.nvim_feedkeys(unindent, "ni", false)
		return
	end

	local start_index = li_cursor_coords.list_index
	local end_index = math.min(#li_block, start_index + vim.v.count1 - 1)

	list_manipulation.apply_unindent(li_block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function callback.normal_indent_op()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		return ">"
	end

	operator.set_pending_li_block({
		li_block_bounds = li_block_bounds,
		li_block = li_block,
		read_time_lines = read_time_lines,
		li_cursor_coords = li_cursor_coords,
		to_put_separator_at_start = to_put_separator_at_start,
		to_put_separator_at_end = to_put_separator_at_end,
		scope = scope,
	})

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.normal_indent"
	return "g@"
end

function callback.normal_unindent_op()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		return "<"
	end

	operator.set_pending_li_block({
		li_block_bounds = li_block_bounds,
		li_block = li_block,
		read_time_lines = read_time_lines,
		li_cursor_coords = li_cursor_coords,
		to_put_separator_at_start = to_put_separator_at_start,
		to_put_separator_at_end = to_put_separator_at_end,
		scope = scope,
	})

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.normal_unindent"
	return "g@"
end

function callback.normal_o()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		local row = vim.api.nvim_win_get_cursor(0)[1]
		local handled, cursor_pos = quote.continue_quote_line(row)
		if handled then
			vim.cmd("startinsert!")
			vim.api.nvim_win_set_cursor(0, cursor_pos)
			return
		end

		vim.api.nvim_feedkeys("o", "ni", false)
		return
	end

	list_manipulation.apply_normal_o(li_block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		true,
		scope
	)
	vim.api.nvim_win_set_cursor(0, { cursor_coords.row, cursor_coords.col })
	vim.cmd("startinsert!")
end

function callback.normal_format()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		quote.canonicalize_wide_block(vim.api.nvim_win_get_cursor(0)[1])
		return
	end

	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function callback.normal_ordered()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		return
	end

	list_manipulation.normal_toggle_ordered_type(li_block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function callback.normal_completion()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		return
	end

	list_manipulation.normal_toggle_completion(li_block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function callback.normal_task()
	local li_block_bounds, li_block, read_time_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, scope =
		buffer.get_list_block_around_cursor()

	if li_block_bounds == nil then
		return
	end

	list_manipulation.normal_toggle_task(li_block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, li_block, li_block_bounds, scope)

	buffer.draw_list_items(
		li_block,
		read_time_lines,
		li_block_bounds,
		cursor_coords,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		scope
	)
end

function callback.visual_indent()
	local li_block_bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if
		li_block_bounds == nil
		or highlight_bound_row < li_block_bounds.upper
		or highlight_bound_row > li_block_bounds.lower
	then
		return ">"
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_indent"
	return "g@"
end

function callback.visual_unindent()
	local li_block_bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if
		li_block_bounds == nil
		or highlight_bound_row < li_block_bounds.upper
		or highlight_bound_row > li_block_bounds.lower
	then
		return "<"
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_unindent"
	return "g@"
end

function callback.visual_ordered()
	local li_block_bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if
		li_block_bounds == nil
		or highlight_bound_row < li_block_bounds.upper
		or highlight_bound_row > li_block_bounds.lower
	then
		return
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_toggle_ordered"
	return "g@"
end

function callback.visual_completion()
	local li_block_bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if
		li_block_bounds == nil
		or highlight_bound_row < li_block_bounds.upper
		or highlight_bound_row > li_block_bounds.lower
	then
		return
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_toggle_completion"
	return "g@"
end

function callback.visual_task()
	local li_block_bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if
		li_block_bounds == nil
		or highlight_bound_row < li_block_bounds.upper
		or highlight_bound_row > li_block_bounds.lower
	then
		return
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_toggle_task"
	return "g@"
end

return M
