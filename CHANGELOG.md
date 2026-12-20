## Version 0.3

- [x] Recognise a task list item written with any legal Markdown list marker,
      not just `-` and `N.`: `* [x]`, `+ [ ]` and `10) [x]` are tasks now, and
      are canonicalised to the `-` and `N.` flavours on format
- [x] Support intelligent auto-completion and handling of quote blocks. List
      auto-completion also works as expected inside quote blocks.
- [x] Make multiline list item handling configurable with the new
      `multiline_requires_whitespace` option: when enabled, prose text directly
      below a list item is only considered part of the list item contents if it
      starts with at least one whitespace character
- [x] Fix bug where indenting a list block inserted the separator blank row
      above the block instead of below it
- [ ] Fix behaviour of \<CR\> on an empty list item in list blocks that have the
      root item high up (it should return out of the list block, instead of
      demoting the whole list block which is what happens currently)

## Version 0.2

- [x] Fix buffer write bug that caused more line writes than was necessary
- [x] Improve inference of indented list element type:
  - Scan as many list elements above the current one to infer as much as
    possible about every indent level (current implementation only looks at
    directly preceding element)
  - Override inference using element directly after the indent selection only
    for indent levels that were not inferable from the list item directly
    preceding selection
- [x] Make inference of task item completion status robust:
  - In general, after any smark-driven edit, the completion statuses of all
    list items in the current list block remain sane
  - For example, smark now works so that when adding a new line (using \<CR\>
    or o) inside of a task list block, the parent level item becomes marked as
    incomplete (because there is now at least one child that is incomplete)
- [x] Add method to toggle task list:
  - [x] For normal mode
  - [x] For visual mode
- [x] Make it so that when list elements are fully outdented (they are no
      longer list elements), empty lines are added in the spaces between any
      adjacent list elements and normal paragraph lines
- [x] Change behaviour of \<CR\> to demote empty bullets even if there are more
      bullets in front of it
- [x] Implement configuration options:
  - [x] Keymaps

## Version 0.1

- [x] Automatically insert bullets with \<CR\>
- [x] Handle insertion with "o"
- [x] Handle insertion from middle of line
- [x] Handle end list if list item empty
- [x] Handle numbered bullets
- [x] Handle checkbox bullets
- [x] Accept all valid markdown list elements (-, \*, +, etc.)
- [x] Handle block auto-formatting
- [x] Handle indentation:
  - [x] Automatically increase indentation on ending bullet with colon
  - [x] Override \<C-t\> and \<C-d\> in insert mode
  - [x] Override >> and << commands
  - [x] Override > and < operators in normal mode
  - [x] Override > and < operators in visual mode
  - [x] Handle over-outdentation (in visual mode you can outdent an arbitrary
        number of times)
  - [x] Automatically detect ordered/unordered after ending bullet with colon
  - [x] Study and handle hyper-indented lists (root item already starts with
        positive indent spaces)
  - [x] Change behaviour of carriage return on empty lists to outdent one level
        instead of completely exiting the list
- [x] Add method to toggle list ordered types:
  - [x] For normal mode
  - [x] For visual mode
- [x] Handle checking task markers:
  - [x] For normal mode:
    - [x] Make it so that ticking all children automatically ticks the parent
  - [x] For visual mode
- [x] Update only lines whose content change
- [x] Bind format fixing routine by itself to a keymap
- [x] Handle multi-line bullets:
  - [x] Update list item schema to handle multi-line content
  - [x] Update code to scan document and generate list items
  - [x] Update code to write list items to screen
  - [x] Make sure insert \<CR\> is working
  - [x] Make sure normal o is working
  - [x] Make sure in/outdent keybinds are working
  - [x] Make sure list formatting / numbering / ticking shortcuts are working
- [x] Bug fixes
  - [x] Fix bug of new incremental update system where line updates are out of
        sync if starting text is non-standard
  - [x] Fix numbering bug when indenting mixed ordered and unordered lists
  - [x] Detection of empty lines as content if list block above
  - [x] Toggling ordered type at end of block causes issues
- [x] Cleaning code:
  - [x] Clean up "apply_insert_cr" and "apply_normal_o" to internally
        incorporate formatting, numbering and indent fixes
- [x] Add integration tests:
  - [x] Test newline
  - [x] Test indentation
  - [x] Test formatting commands
- [x] Prepare repo for public release:
  - [x] Add basic documentation
  - [x] Add license
  - [x] Set up CI for running tests
  - [x] Test CI
