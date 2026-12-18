local M = {}

---Build the scope through which the inner list logic sees the text around the
---cursor. Only rows of the contiguous wide quote block containing the cursor
---are in scope. Within it, a line whose quote level is at least the cursor's is
---seen with the cursor's level stripped; a shallower line lies outside the
---cursor's quote and reads as nil. Returns nil if the cursor line is not inside
---a quote block.
---
---@param cursor_row integer 1-indexed row number of the cursor
---@return TextScope|nil scope
function M.get_scope(cursor_row)
	local cursor_raw = M.get_buffer_line(cursor_row)
	if cursor_raw == nil then
		return nil
	end

	local cursor_level = M.quote_level(cursor_raw)
	if cursor_level == 0 then
		return nil
	end

	local cursor_prefix_len = #cursor_raw - #M.strip_levels(cursor_raw, cursor_level)
	local wide_upper, wide_lower = M.wide_block_bounds(cursor_row)

	return {
		get_line = function(row)
			if row < wide_upper or row > wide_lower then
				return nil
			end
			local raw = M.get_buffer_line(row)
			if raw == nil then
				return nil
			end
			if M.quote_level(raw) < cursor_level then
				return nil
			end
			return M.strip_levels(raw, cursor_level)
		end,
		entry_col = function(col)
			return math.max(col - cursor_prefix_len, 0)
		end,
		-- The cursor always lands on a drawn line, and every drawn line is
		-- prefixed with the cursor-level canonical prefix on write.
		exit_col = function(row, col)
			return col + #M.canonical_prefix(cursor_level)
		end,
		write = function(
			li_block_bounds,
			read_time_lines,
			write_time_lines,
			new_line_numbers,
			cursor_coords,
			relative_cursor_line_num
		)
			local prefix = M.canonical_prefix(cursor_level)
			local final_lines = {}

			for row = wide_upper, li_block_bounds.upper - 1 do
				final_lines[#final_lines + 1] = M.canonicalize_line(M.get_buffer_line(row), cursor_level)
			end
			for _, s in ipairs(write_time_lines) do
				final_lines[#final_lines + 1] = prefix .. s
			end
			for row = li_block_bounds.lower + 1, wide_lower do
				final_lines[#final_lines + 1] = M.canonicalize_line(M.get_buffer_line(row), cursor_level)
			end

			vim.api.nvim_buf_set_lines(0, wide_upper - 1, wide_lower, false, final_lines)
			cursor_coords.row = li_block_bounds.upper - 1 + relative_cursor_line_num
		end,
	}
end

---Split a quote line at the cursor, or open a continuation line below it,
---keeping a canonical quote prefix on both resulting lines. The desired
---cursor position is returned rather than applied, because setting the
---cursor while still in normal mode can clamp it to the last character.
---
---@param row integer 1-indexed row number of the cursor
---@param col integer|nil 0-indexed column number of the cursor; nil means
---the cursor is treated as being at the end of the line
---@return boolean handled False if the line is not inside a quote block
---@return integer[]|nil cursor_pos Desired cursor position as {row, col}
function M.continue_quote_line(row, col)
	local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
	local level = M.quote_level(line)
	if level == 0 then
		return false
	end

	local content = M.strip_levels(line, level)
	local prefix = M.canonical_prefix(level)
	local split
	if col == nil then
		split = #content
	else
		split = math.max(col - (#line - #content), 0)
	end

	vim.api.nvim_buf_set_lines(0, row - 1, row, false, {
		prefix .. content:sub(1, split),
		prefix .. content:sub(split + 1),
	})

	return true, { row + 1, #prefix }
end

---Canonicalise every line of the wide quote block containing the cursor row,
---re-emitting each at the cursor row's quote level per the K rule. Does
---nothing when the cursor row is not inside a quote block.
---
---@param cursor_row integer 1-indexed row number of the cursor
function M.canonicalize_wide_block(cursor_row)
	local wide_upper, wide_lower = M.wide_block_bounds(cursor_row)
	if wide_upper == nil then
		return
	end

	local cursor_level = M.quote_level(M.get_buffer_line(cursor_row))
	local final_lines = {}
	for row = wide_upper, wide_lower do
		final_lines[#final_lines + 1] = M.canonicalize_line(M.get_buffer_line(row), cursor_level)
	end

	vim.api.nvim_buf_set_lines(0, wide_upper - 1, wide_lower, false, final_lines)
end

---The contiguous run of quote lines (quote level >= 1) containing the cursor
---row, extended up and down until a level-0 line or the buffer edge.
---
---@param cursor_row integer 1-indexed row number of the cursor
---@return integer|nil upper First row of the wide block, or nil if the cursor
---row is not inside a quote block
---@return integer|nil lower Last row of the wide block
function M.wide_block_bounds(cursor_row)
	local cursor_raw = M.get_buffer_line(cursor_row)
	if cursor_raw == nil or M.quote_level(cursor_raw) == 0 then
		return nil
	end

	local wide_upper = cursor_row
	while wide_upper > 1 do
		local raw = M.get_buffer_line(wide_upper - 1)
		if raw == nil or M.quote_level(raw) == 0 then
			break
		end
		wide_upper = wide_upper - 1
	end

	local wide_lower = cursor_row
	while wide_lower < vim.api.nvim_buf_line_count(0) do
		local raw = M.get_buffer_line(wide_lower + 1)
		if raw == nil or M.quote_level(raw) == 0 then
			break
		end
		wide_lower = wide_lower + 1
	end

	return wide_upper, wide_lower
end

---@param row integer 1-indexed row number
---@return string|nil line The line content, or nil if the row is outside the
---buffer
function M.get_buffer_line(row)
	if row < 1 or row > vim.api.nvim_buf_line_count(0) then
		return nil
	end
	return vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1]
end

---Canonicalise a line for rewriting inside a quote scope: strip up to k
---leading quote levels and re-emit them in canonical form.
---
---@param line string
---@param k integer Maximum number of quote levels to consider
---@return string
function M.canonicalize_line(line, k)
	local level = math.min(M.quote_level(line), k)
	return M.canonical_prefix(level) .. M.strip_levels(line, level)
end

---@param line string
---@return integer level Number of leading quote levels
function M.quote_level(line)
	local pos = 1
	local level = 0
	while true do
		while line:sub(pos, pos):match("%s") do
			pos = pos + 1
		end
		if line:sub(pos, pos) ~= ">" then
			break
		end
		level = level + 1
		pos = pos + 1
		if line:sub(pos, pos) == " " then
			pos = pos + 1
		end
	end
	return level
end

---@param line string
---@param k integer Number of quote levels to remove
---@return string content The line without its leading quote levels
function M.strip_levels(line, k)
	local pos = 1
	for _ = 1, k do
		while line:sub(pos, pos):match("%s") do
			pos = pos + 1
		end
		if line:sub(pos, pos) == ">" then
			pos = pos + 1
			if line:sub(pos, pos) == " " then
				pos = pos + 1
			end
		end
	end
	return line:sub(pos)
end

---@param k integer
---@return string prefix Canonical quote prefix for k levels
function M.canonical_prefix(k)
	return string.rep("> ", k)
end

return M
