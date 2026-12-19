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

---Render rows as a Lua array literal for the child.
---@param rows string[]
---@return string
local function lua_array(rows)
	local literals = {}
	for _, row in ipairs(rows) do
		literals[#literals + 1] = string.format("%q", row)
	end
	return table.concat(literals, ", ")
end

---Read each row as its own quote level and the inner text inside it, the way
---the quote layer strips a row down. Pure over its input: no buffer needed.
---@param lines string[]
---@return table[] each entry is {level, inner}
local function parse_rows(lines)
	return child.lua_get(string.format(
		[[
			(function()
				local quote = require("smark.quote")
				local rows = {}
				for _, line in ipairs({ %s }) do
					local level = quote.quote_level(line)
					rows[#rows + 1] = { level, quote.strip_levels(line, level) }
				end
				return rows
			end)()
		]],
		lua_array(lines)
	))
end

---Call the pure level-stack builder with the rows handed in directly: it is
---pure over its inputs, so no buffer setup is needed.
---@param rows string[]
---@param cursor_row integer
---@param cursor_col integer|nil
---@return table
local function stack_for(rows, cursor_row, cursor_col)
	return child.lua_get(string.format(
		[[
			(function()
				local quote = require("smark.quote")
				local stack, buffers = quote.level_stack_at_cursor({ %s }, %d, %s)
				return { stack = stack, buffers = buffers }
			end)()
			]],
		lua_array(rows),
		cursor_row,
		cursor_col == nil and "nil" or tostring(cursor_col)
	))
end

---Run the pure read side and the cascade over the rows with the list layer
---skipped: `below_rows` is the innermost level's own buffer. The cursor's
---whole quote block comes back canonicalised.
---@param rows string[]
---@param cursor_row integer
---@return string[]
local function cascade_for(rows, cursor_row)
	return child.lua_get(string.format(
		[[
			(function()
				local quote = require("smark.quote")
				local levels, buffers = quote.level_stack_at_cursor({ %s }, %d, nil)
				return quote.cascade(levels, buffers, buffers[#levels])
			end)()
			]],
		lua_array(rows),
		cursor_row
	))
end

T["read_rules"] = new_set()

T["read_rules"]["reports every row at its own uncapped level"] = function()
	eq(parse_rows({ "> foo", ">bar", "> > baz", ">>>quz" }), {
		{ 1, "foo" },
		{ 1, "bar" },
		{ 2, "baz" },
		{ 3, "quz" },
	})
end

T["read_rules"]["never nils out a deeper row"] = function()
	eq(parse_rows({ "> - foo", "> > - bar" }), {
		{ 1, "- foo" },
		{ 2, "- bar" },
	})
end

T["read_rules"]["reports a shallower row at its own level too"] = function()
	eq(parse_rows({ "> > - foo", "> >", "> > > bar" }), {
		{ 2, "- foo" },
		{ 2, "" },
		{ 3, "bar" },
	})
end

T["read_rules"]["strips exactly the row's own levels, keeping inner spacing"] = function()
	eq(parse_rows({ ">   foo" }), {
		{ 1, "  foo" },
	})
end

T["read_rules"]["treats indentation as independent of quote level"] = function()
	eq(parse_rows({ ">  > foo" }), {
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

T["indent"] = new_set()

T["indent"]["comes from the first row of the block, block-wide"] = function()
	child.api.nvim_buf_set_lines(0, 0, -1, true, { "  > foo", "> bar" })
	eq(child.lua_get([[require("smark.quote").block_indent(1)]]), 2)
	child.api.nvim_buf_set_lines(0, 0, -1, true, { "> foo", "  > bar" })
	eq(child.lua_get([[require("smark.quote").block_indent(1)]]), 0)
end

T["indent"]["counts a tab as one space, permissive like the list layer"] = function()
	child.api.nvim_buf_set_lines(0, 0, -1, true, { "\t> foo" })
	eq(child.lua_get([[require("smark.quote").block_indent(1)]]), 1)
	child.api.nvim_buf_set_lines(0, 0, -1, true, { "  \t> foo" })
	eq(child.lua_get([[require("smark.quote").block_indent(1)]]), 3)
end

T["level_stack"] = new_set()

T["level_stack"]["builds one level per nesting degree, outermost first"] = function()
	local result = stack_for({ "> Para", "> > x", "> > > - Foo" }, 3, nil)
	eq(result.stack, {
		{ level = 1, upper = 1, lower = 3, separator_above = false, separator_below = false },
		{ level = 2, upper = 2, lower = 3, separator_above = true, separator_below = false },
		{ level = 3, upper = 3, lower = 3, separator_above = true, separator_below = false },
	})
	eq(result.buffers, {
		{ "Para", "> x", "> > - Foo" },
		{ "x", "> - Foo" },
		{ "- Foo" },
	})
end

T["level_stack"]["treats a bare quote row as carrying no content"] = function()
	local result = stack_for({ "> > x", "> " }, 1, nil)
	eq(result.stack, {
		{ level = 1, upper = 1, lower = 2, separator_above = false, separator_below = false },
		{ level = 2, upper = 1, lower = 1, separator_above = false, separator_below = false },
	})
end

T["level_stack"]["counts only the levels the cursor has passed in insert mode"] = function()
	local result = child.lua_get([[
		(function()
			local quote = require("smark.quote")
			local full = quote.level_stack_at_cursor({ ">>>>foo" }, 1, nil)
			local partial = quote.level_stack_at_cursor({ ">>>>foo" }, 1, 2)
			return { #full, #partial }
		end)()
	]])
	eq(result, { 4, 2 })
end

T["level_stack"]["raises a separator against a level-0 neighbour with text"] = function()
	local result = stack_for({ "Para", "> - Foo" }, 2, nil)
	eq(result.stack, {
		{ level = 1, upper = 2, lower = 2, separator_above = true, separator_below = false },
	})
	eq(result.buffers, { { "- Foo" } })
end

T["level_stack"]["stacks every level when the cursor row is the deepest"] = function()
	local result = stack_for({ "> > - Foo", "Para" }, 1, nil)
	eq(result.stack, {
		{ level = 1, upper = 1, lower = 1, separator_above = false, separator_below = true },
		{ level = 2, upper = 1, lower = 1, separator_above = false, separator_below = false },
	})
	eq(result.buffers, { { "> - Foo" }, { "- Foo" } })
end

T["level_stack"]["returns nil outside a quote block"] = function()
	local result = child.lua_get([[
		(function()
			local quote = require("smark.quote")
			return quote.level_stack_at_cursor({ "Para", "- foo" }, 1, nil) == nil
		end)()
	]])
	eq(result, true)
end

T["cascade"] = new_set()

T["cascade"]["rebuilds the worked example, separating every nesting boundary"] = function()
	eq(cascade_for({ "> Para", "> > x", "> > > - Foo" }, 3), {
		"> Para",
		"> ",
		"> > x",
		"> > ",
		"> > > - Foo",
	})
end

T["cascade"]["appends the level's own rows below a nested block"] = function()
	eq(cascade_for({ "> > > c", "> > d" }, 1), {
		"> > > c",
		"> > ",
		"> > d",
	})
end

T["cascade"]["canonicalises deeper rows only down to the cursor's level"] = function()
	eq(cascade_for({ "> > a", ">>>b" }, 1), {
		"> > a",
		"> > >b",
	})
end

T["cascade"]["fully canonicalises a sibling row and separates it"] = function()
	eq(cascade_for({ "> > a", ">b", "> > c" }, 1), {
		"> > a",
		"> ",
		"> b",
		"> > c",
	})
end

return T
