local new_set = MiniTest.new_set
local eq = MiniTest.expect.equality
local child = MiniTest.new_child_neovim()

local T = new_set({
	hooks = {
		pre_case = function()
			child.restart({ "-u", "scripts/minimal_init.lua" })
			child.lua([[require('smark').setup()]])
			child.g.mapleader = " "
			child.bo.filetype = "markdown"
		end,
		post_once = child.stop,
	},
})

T["quote_CR"] = new_set()

T["quote_CR"]["continues quote line at end of line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> foo",
		"> ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 2 })
end

T["quote_CR"]["splits quote line and keeps prefix on both lines"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> foo" })
	child.api.nvim_win_set_cursor(0, { 1, 3 })
	child.type_keys("i<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> f",
		"> oo",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_CR"]["canonicalises non-canonical quote line when splitting"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">foo" })
	child.api.nvim_win_set_cursor(0, { 1, 2 })
	child.type_keys("i<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> f",
		"> oo",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_CR"]["splits a bare quote marker into two canonical quote lines"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> ",
		"> ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 2 })
end

T["quote_CR"]["continues a nested quote line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > foo",
		"> > ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_CR"]["acts normal outside of quote blocks"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "Foobar" })
	child.api.nvim_win_set_cursor(0, { 1, 3 })
	child.type_keys("i<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"Foo",
		"bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_o"] = new_set()

T["quote_o"]["opens a continuation line below a quote line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("o")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> foo",
		"> ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 2 })
	eq(child.api.nvim_get_mode().mode, "i")
end

T["quote_list"] = new_set()

T["quote_list"]["preserves ordered list type across quote separator line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"> - foo",
		">   - bar",
		">",
		"> 1. baz",
		"> 2. qux",
	})
	child.api.nvim_win_set_cursor(0, { 5, 0 })
	child.type_keys(">>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		">   - bar",
		"> ",
		"> 1. baz",
		">    1. qux",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 5, 0 })
end

T["quote_list"]["continues a quoted list item with CR"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> - ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_list"]["canonicalises a bare separator line inside the quote on write"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", ">", "> bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> - ",
		"> ",
		"> bar",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_list"]["outdents a nested quoted list item"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", ">   - bar" })
	child.api.nvim_win_set_cursor(0, { 2, 0 })
	child.type_keys("<lt><lt>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> - bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_list"]["indents a quoted list item with the cursor on the quote marker"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(">>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		">   - foo",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 1, 0 })
end

T["quote_list"]["acts normally outside of quote blocks"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "- foo", "  - bar", "", "1. baz", "2. qux" })
	child.api.nvim_win_set_cursor(0, { 5, 0 })
	child.type_keys(">>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"- foo",
		"  - bar",
		"",
		"1. baz",
		"   1. qux",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 5, 0 })
end

T["quote_ops"] = new_set()

T["quote_ops"]["lf formats a quoted list"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"> 1. Foo",
		">  1. Bar",
		"> 999999999. Baz",
		">      - Noice",
		">      - Sheesh",
	})
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> 1. Foo",
		"> 2. Bar",
		"> 3. Baz",
		">    - Noice",
		">    - Sheesh",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lo toggles a quoted ordered list"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"> 1. Foo",
		">    - Bar",
		">    - Baz",
		">    - Noice",
		"> 2. Sheesh",
	})
	child.api.nvim_win_set_cursor(0, { 5, 0 })
	child.type_keys(" lo")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - Foo",
		">   - Bar",
		">   - Baz",
		">   - Noice",
		"> - Sheesh",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lx toggles completion status inside a quote"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"> 1. [ ] Foo",
		">    - [x] Bar",
		">    - [ ] Baz",
	})
	child.api.nvim_win_set_cursor(0, { 3, 0 })
	child.type_keys(" lx")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> 1. [x] Foo",
		">    - [x] Bar",
		">    - [x] Baz",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lt toggles task items inside a quote"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"> 1. Foo",
		">    - Bar",
		">      1. Baz",
		">    - Sheesh",
	})
	child.api.nvim_win_set_cursor(0, { 2, 0 })
	child.type_keys(" lt")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> 1. Foo",
		">    - [ ] Bar",
		">      1. Baz",
		">    - [ ] Sheesh",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"][">j indents a quoted list block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "> - bar", "> - baz" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(">j")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		">   - foo",
		">   - bar",
		">   - baz",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["Vj> indents a quoted list block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "> - bar", "> - baz" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("Vj>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		">   - foo",
		">   - bar",
		">   - baz",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"][">j straddling the quote boundary clips to the quoted block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "> - bar", "- baz" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(">j")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		">   - foo",
		">   - bar",
		"- baz",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["Vj lo toggles ordered type inside a quote"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, {
		"> 1. Foo",
		">    - Bar",
		">    - Baz",
		">    - Noice",
		"> 2. Sheesh",
	})
	child.api.nvim_win_set_cursor(0, { 2, 0 })
	child.type_keys("Vj lo")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> 1. Foo",
		">    1. Bar",
		">    2. Baz",
		">    - Noice",
		"> 2. Sheesh",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["o continues a quoted task item"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - [ ] foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("o")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - [ ] foo",
		"> - [ ] ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 8 })
	eq(child.api.nvim_get_mode().mode, "i")
end

T["quote_ops"]["<C-d> outdents a quoted list item"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">   - foo" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys("i<C-d>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 1, 4 })
	eq(child.api.nvim_get_mode().mode, "i")
end

T["quote_ops"][">> indents a quoted multi-line item with its continuation"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", ">   bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(">>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		">   - foo",
		">     bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["i<CR> splitting a quoted continuation line makes a quoted item"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", ">   bar" })
	child.api.nvim_win_set_cursor(0, { 2, 4 })
	child.type_keys("i<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> - bar",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_ops"]["an inserted row inherits the quote level of its block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > - foo", "> > - bar" })
	child.api.nvim_win_set_cursor(0, { 2, 4 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > - foo",
		"> > - bar",
		"> > - ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 3, 6 })
end

T["quote_ops"]["an inserted row inherits the level even when the next row is deeper"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "> > bar" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> - ",
		"> > bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["a row opened with o inherits the level even when the next row is deeper"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "> > bar" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys("o")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> - ",
		"> > bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lf canonicalises a lone compact quote line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">>foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > foo",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lf canonicalises a quote line missing its space"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> foo",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lf canonicalises a non-list wide block at each row's own level"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">>foo", "> > bar", ">>>baz" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > foo",
		"> > bar",
		"> > > baz",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lf leaves sibling quote blocks untouched when canonicalising"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">>foo", "", ">bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > foo",
		"",
		">bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_ops"]["lf is a no-op on a lone plain line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"foo",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_nested"] = new_set()

T["quote_nested"]["leaves deeper quote lines out of the inner list block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">- foo", ">- bar", "> >baz", ">>>quz" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> - bar",
		"> > baz",
		"> > > quz",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_nested"]["leaves a deeper quote line out of the list block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "> > bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> > bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_nested"]["leaves a deeper list item out of the list block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > - foo", "> > > - bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > - foo",
		"> > > - bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_nested"]["continues a list item inside a nested quote"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > - x" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > - x",
		"> > - ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 2, 6 })
	eq(child.api.nvim_get_mode().mode, "i")
end

T["quote_nested"]["continues a list at the cursor's nested level"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > - foo", "> > - bar" })
	child.api.nvim_win_set_cursor(0, { 2, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > - foo",
		"> > - bar",
		"> > - ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 3, 6 })
end

T["quote_nested"]["canonicalises lines below the block at the cursor level and keeps deeper levels"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > - foo", "> >", "> > > bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > - foo",
		"> > ",
		"> > > bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_nested"]["leaves sibling quote blocks untouched"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "", ">>- bar" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"",
		">>- bar",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_nested"]["leaves shallower quote lines out of the inner list block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> - foo", "> > - bar" })
	child.api.nvim_win_set_cursor(0, { 2, 0 })
	child.type_keys("A<CR>")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> - foo",
		"> > - bar",
		"> > - ",
	}

	eq(result_buffer, expected_buffer)
	eq(child.api.nvim_win_get_cursor(0), { 3, 6 })
end

T["quote_ops"]["lf ignores the cursor column"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { ">>foo", "> > bar", ">>>baz" })
	child.api.nvim_win_set_cursor(0, { 1, 15 })
	child.type_keys(" lf")

	local result_buffer = child.api.nvim_buf_get_lines(0, 0, -2, true)
	local expected_buffer = {
		"> > foo",
		"> > bar",
		"> > > baz",
	}

	eq(result_buffer, expected_buffer)
end

T["quote_cursor_in_prefix"] = new_set()

T["quote_cursor_in_prefix"]["splits at the cursor when it sits inside the prefix"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 2 })
	child.type_keys("i<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "> ", "> > foo" })
	eq(child.api.nvim_win_get_cursor(0), { 2, 2 })
end

T["quote_cursor_in_prefix"]["counts a level the cursor has already passed"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 3 })
	child.type_keys("i<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "> > ", "> > foo" })
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_cursor_in_prefix"]["leaves the quote block when no level lies left of the cursor"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.type_keys("i<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "", "> > foo" })
	eq(child.api.nvim_win_get_cursor(0), { 2, 0 })
end

T["quote_cursor_in_prefix"]["still splits the content once past the prefix"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "> > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 5 })
	child.type_keys("i<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "> > f", "> > oo" })
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_indent"] = new_set()

T["quote_indent"]["keeps the indent of the block's first row"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > foo" })
end

T["quote_indent"]["keeps a wider indent"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "    > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "    > foo" })
end

T["quote_indent"]["keeps the space after the quote marker"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  >   foo" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  >   foo" })
end

T["quote_indent"]["keeps the indent of a nested quote"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > > foo" })
end

T["quote_indent"]["counts a tab in the indent as one space"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "\t> foo" })
	child.api.nvim_win_set_cursor(0, { 1, 5 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { " > foo" })
end

T["quote_indent"]["counts a tab after spaces as one space each"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  \t> foo" })
	child.api.nvim_win_set_cursor(0, { 1, 6 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "   > foo" })
end

T["quote_indent"]["applies the first row's indent to the whole block"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > foo", "> bar" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > foo", "  > bar" })
end

T["quote_indent"]["lands the cursor past the indent when a row is inserted"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > - foo" })
	child.api.nvim_win_set_cursor(0, { 1, 6 })
	child.type_keys("A<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > - foo", "  > - " })
	eq(child.api.nvim_win_get_cursor(0), { 2, 6 })
end

T["quote_indent"]["normalises a tab-indented sibling to spaces"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > foo", "\t> bar" })
	child.api.nvim_win_set_cursor(0, { 1, 4 })
	child.type_keys(" lf")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > foo", "  > bar" })
end

T["quote_indent"]["keeps the indent when splitting a quote line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 3 })
	child.type_keys("i<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > ", "  > > foo" })
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_indent"]["normalises a tab indent when splitting a quote line"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "\t> foo" })
	child.api.nvim_win_set_cursor(0, { 1, 2 })
	child.type_keys("i<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { " > ", " > foo" })
	eq(child.api.nvim_win_get_cursor(0), { 2, 3 })
end

T["quote_indent"]["opens an indented continuation line with o"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > foo" })
	child.api.nvim_win_set_cursor(0, { 1, 3 })
	child.type_keys("o")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > foo", "  > " })
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

T["quote_indent"]["leaves the sibling rows of an indented block alone"] = function()
	child.api.nvim_buf_set_lines(0, 0, -2, true, { "  > foo", "  > bar" })
	child.api.nvim_win_set_cursor(0, { 1, 3 })
	child.type_keys("i<CR>")

	eq(child.api.nvim_buf_get_lines(0, 0, -2, true), { "  > ", "  > foo", "  > bar" })
	eq(child.api.nvim_win_get_cursor(0), { 2, 4 })
end

return T
