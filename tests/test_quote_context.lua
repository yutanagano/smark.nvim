local new_set = MiniTest.new_set
local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = new_set({
	hooks = {
		pre_case = function()
			child.restart({ "-u", "scripts/minimal_init.lua" })
			child.lua("require('smark').setup()")
			child.bo.filetype = "markdown"
		end,
		post_once = child.stop,
	},
})

---Build the quote context for the cursor and read every row of the block, so
---the read rules can be asserted without going through the list layer.
---@param lines string[]
---@param cursor_row integer
---@param cursor_col integer
---@return table|nil
local function context_for(lines, cursor_row, cursor_col)
	-- Replace the whole buffer, so the trailing empty line the usual -2 idiom
	-- leaves behind does not count towards the block bounds.
	child.api.nvim_buf_set_lines(0, 0, -1, true, lines)
	return child.lua_get(string.format(
		[[
			(function()
				local quote = require("smark.quote")
				local ctx = quote.at_cursor(%d, %d)
				local rows = {}
				for row = ctx.upper, ctx.lower do
					local quote_line = ctx.line(row)
					rows[#rows + 1] = { quote_line.level, quote_line.inner }
				end
				return {
					indent = ctx.indent,
					level = ctx.level,
					cursor_level = ctx.cursor_level,
					rows = rows,
				}
			end)()
			]],
		cursor_row,
		cursor_col
	))
end

---Assert the level/inner pairs every row of the block reports.
---@param lines string[]
---@param cursor_row integer
---@param cursor_col integer
---@param expected table[] Each entry is {level, inner}
local function expect_rows(lines, cursor_row, cursor_col, expected)
	eq(context_for(lines, cursor_row, cursor_col).rows, expected)
end

T["read_rules"] = new_set()

T["read_rules"]["reports every row at its own uncapped level"] = function()
	expect_rows({ "> foo", ">bar", "> > baz", ">>>quz" }, 1, 4, {
		{ 1, "foo" },
		{ 1, "bar" },
		{ 2, "baz" },
		{ 3, "quz" },
	})
end

T["read_rules"]["never nils out a deeper row"] = function()
	expect_rows({ "> - foo", "> > - bar" }, 1, 4, {
		{ 1, "- foo" },
		{ 2, "- bar" },
	})
end

T["read_rules"]["reports a shallower row at its own level too"] = function()
	expect_rows({ "> > - foo", "> >", "> > > bar" }, 2, 4, {
		{ 2, "- foo" },
		{ 2, "" },
		{ 3, "bar" },
	})
end

T["read_rules"]["strips exactly the row's own levels, keeping inner spacing"] = function()
	expect_rows({ ">   foo" }, 1, 4, {
		{ 1, "  foo" },
	})
end

T["read_rules"]["treats indentation as independent of quote level"] = function()
	expect_rows({ ">  > foo" }, 1, 4, {
		{ 2, "foo" },
	})
end

T["levels_left_of"] = new_set()

T["levels_left_of"]["counts only the levels the cursor has passed"] = function()
	local result = child.lua_get([[
		(function()
			local quote = require("smark.quote")
			return {
				quote.levels_left_of("> > foo", 0),
				quote.levels_left_of("> > foo", 1),
				quote.levels_left_of("> > foo", 2),
				quote.levels_left_of("> > foo", 3),
				quote.levels_left_of("> > foo", 4),
				quote.levels_left_of("foo", 0),
				quote.levels_left_of(">  > foo", 1),
			}
		end)()
	]])
	eq(result, { 0, 1, 1, 2, 2, 0, 1 })
end

T["cursor_level"] = new_set()

T["cursor_level"]["honours the column while level ignores it"] = function()
	local at_col_2 = context_for({ "> > foo" }, 1, 2)
	local at_col_4 = context_for({ "> > foo" }, 1, 4)

	eq(at_col_2.level, 2)
	eq(at_col_2.cursor_level, 1)
	eq(at_col_4.level, 2)
	eq(at_col_4.cursor_level, 2)
end

T["indent"] = new_set()

T["indent"]["comes from the first row of the block, block-wide"] = function()
	eq(context_for({ "  > foo", "> bar" }, 1, 4).indent, 2)
	eq(context_for({ "> foo", "  > bar" }, 1, 4).indent, 0)
end

T["indent"]["counts a tab as one space, permissive like the list layer"] = function()
	eq(context_for({ "\t> foo" }, 1, 5).indent, 1)
	eq(context_for({ "  \t> foo" }, 1, 6).indent, 3)
end

T["outside_a_quote_block"] = new_set()

T["outside_a_quote_block"]["gives a level-0 context over the whole buffer"] = function()
	child.api.nvim_buf_set_lines(0, 0, -1, true, { "foo", "- bar", "> quoted" })
	local ctx = child.lua_get([[
		(function()
			local quote = require("smark.quote")
			local ctx = quote.at_cursor(1, 0)
			return { upper = ctx.upper, lower = ctx.lower, indent = ctx.indent, level = ctx.level, cursor_level = ctx.cursor_level }
		end)()
	]])

	eq(ctx.upper, 1)
	eq(ctx.lower, 3)
	eq(ctx.indent, 0)
	eq(ctx.level, 0)
	eq(ctx.cursor_level, 0)
end

T["outside_a_quote_block"]["reads plain lines verbatim, quote lines included"] = function()
	eq(context_for({ "foo", "- bar", "> quoted" }, 1, 0).rows, {
		{ 0, "foo" },
		{ 0, "- bar" },
		{ 1, "quoted" },
	})
end

T["outside_a_quote_block"]["never reports nil for any row in the buffer"] = function()
	child.api.nvim_buf_set_lines(0, 0, -1, true, { "foo", "- bar", "> quoted" })
	local result = child.lua_get([[
		(function()
			local quote = require("smark.quote")
			local ctx = quote.at_cursor(1, 0)
			local nils = 0
			for row = 1, 3 do
				if ctx.line(row) == nil then
					nils = nils + 1
				end
			end
			return { nils = nils, past_end = ctx.line(4) == nil }
		end)()
	]])

	eq(result.nils, 0)
	eq(result.past_end, true)
end

return T
