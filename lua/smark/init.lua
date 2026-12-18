local buffer = require("smark.buffer")
local config = require("smark.config")
local cursor = require("smark.cursor")
local list_manipulation = require("smark.list_manipulation")
local quote = require("smark.quote")
local operator = require("smark.operator")

local M = {}
local callback = {}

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
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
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

	local new_line_at_cursor = list_manipulation.apply_insert_newline(block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	local written_row = buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		new_line_at_cursor,
		ctx
	)
	vim.api.nvim_win_set_cursor(0, { written_row, cursor_coords.col })
end

function callback.insert_indent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		local ctrl_t = vim.api.nvim_replace_termcodes("<C-t>", true, false, true)
		vim.api.nvim_feedkeys(ctrl_t, "ni", false)
		return
	end

	list_manipulation.apply_indent(block, li_cursor_coords.list_index, li_cursor_coords.list_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	local written_row = buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
	vim.api.nvim_win_set_cursor(0, { written_row, cursor_coords.col })
end

function callback.insert_unindent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		local ctrl_d = vim.api.nvim_replace_termcodes("<C-d>", true, false, true)
		vim.api.nvim_feedkeys(ctrl_d, "ni", false)
		return
	end

	list_manipulation.apply_unindent(block, li_cursor_coords.list_index, li_cursor_coords.list_index, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	local written_row = buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
	vim.api.nvim_win_set_cursor(0, { written_row, cursor_coords.col })
end

function callback.normal_indent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		local indent = vim.api.nvim_replace_termcodes(string.format("%d>>", vim.v.count1), true, false, true)
		vim.api.nvim_feedkeys(indent, "ni", false)
		return
	end

	local start_index = li_cursor_coords.list_index
	local end_index = math.min(#block, start_index + vim.v.count1 - 1)

	list_manipulation.apply_indent(block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function callback.normal_unindent()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		local unindent = vim.api.nvim_replace_termcodes(string.format("%d<<", vim.v.count1), true, false, true)
		vim.api.nvim_feedkeys(unindent, "ni", false)
		return
	end

	local start_index = li_cursor_coords.list_index
	local end_index = math.min(#block, start_index + vim.v.count1 - 1)

	list_manipulation.apply_unindent(block, start_index, end_index)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function callback.normal_indent_op()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		return ">"
	end

	operator.set_pending_block({
		bounds = bounds,
		block = block,
		source_lines = source_lines,
		li_cursor_coords = li_cursor_coords,
		to_put_separator_at_start = to_put_separator_at_start,
		to_put_separator_at_end = to_put_separator_at_end,
		ctx = ctx,
	})

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.normal_indent"
	return "g@"
end

function callback.normal_unindent_op()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		return "<"
	end

	operator.set_pending_block({
		bounds = bounds,
		block = block,
		source_lines = source_lines,
		li_cursor_coords = li_cursor_coords,
		to_put_separator_at_start = to_put_separator_at_start,
		to_put_separator_at_end = to_put_separator_at_end,
		ctx = ctx,
	})

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.normal_unindent"
	return "g@"
end

function callback.normal_o()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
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

	list_manipulation.apply_normal_o(block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	local written_row = buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		true,
		ctx
	)
	vim.api.nvim_win_set_cursor(0, { written_row, cursor_coords.col })
	vim.cmd("startinsert!")
end

function callback.normal_format()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		quote.canonicalize_wide_block(vim.api.nvim_win_get_cursor(0)[1])
		return
	end

	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function callback.normal_ordered()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		return
	end

	list_manipulation.normal_toggle_ordered(block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function callback.normal_completion()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		return
	end

	list_manipulation.normal_toggle_completion(block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function callback.normal_task()
	local bounds, block, source_lines, li_cursor_coords, to_put_separator_at_start, to_put_separator_at_end, ctx =
		buffer.get_list_block_around_cursor()

	if bounds == nil then
		return
	end

	list_manipulation.normal_toggle_task(block, li_cursor_coords)
	local cursor_coords = cursor.to_absolute_cursor_coords(li_cursor_coords, block, bounds, ctx)

	buffer.draw_list_items(
		block,
		source_lines,
		bounds,
		cursor_coords.row,
		to_put_separator_at_start,
		to_put_separator_at_end,
		false,
		ctx
	)
end

function callback.visual_indent()
	local bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if bounds == nil or highlight_bound_row < bounds.upper or highlight_bound_row > bounds.lower then
		return ">"
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_indent"
	return "g@"
end

function callback.visual_unindent()
	local bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if bounds == nil or highlight_bound_row < bounds.upper or highlight_bound_row > bounds.lower then
		return "<"
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_unindent"
	return "g@"
end

function callback.visual_ordered()
	local bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if bounds == nil or highlight_bound_row < bounds.upper or highlight_bound_row > bounds.lower then
		return
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_toggle_ordered"
	return "g@"
end

function callback.visual_completion()
	local bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if bounds == nil or highlight_bound_row < bounds.upper or highlight_bound_row > bounds.lower then
		return
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_toggle_completion"
	return "g@"
end

function callback.visual_task()
	local bounds = buffer.get_list_block_around_cursor()
	local highlight_bound_row = vim.fn.getpos("v")[2]

	if bounds == nil or highlight_bound_row < bounds.upper or highlight_bound_row > bounds.lower then
		return
	end

	vim.opt.operatorfunc = "v:lua.require'smark.operator'.visual_toggle_task"
	return "g@"
end

return M
