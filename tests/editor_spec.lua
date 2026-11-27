local function copy_fixture(t, name)
	local source = vim.fs.joinpath(vim.env.NOTEBOOK_TEST_ROOT, "fixtures", name)
	local target = vim.fs.joinpath(t.temp_dir, name)

	assert(vim.uv.fs_copyfile(source, target))
	return target
end

return function(t)
	local notebook = require("notebook")
	local facade = require("notebook.facade")
	local editor = require("notebook.editor")
	local sessions = require("notebook.session")

	notebook.setup()

	local path = copy_fixture(t, "rich.ipynb")
	vim.cmd.edit(vim.fn.fnameescape(path))

	local facade_buf = vim.api.nvim_get_current_buf()
	local session = sessions.get(facade_buf)
	local code = session.document.cells[2]

	local mark = session.runtime.cell_extmarks[code.id]
	local row = vim.api.nvim_buf_get_extmark_by_id(facade_buf, facade.namespace, mark, {})[1]

	local editor_buf = assert(editor.open(facade_buf, row + 2))

	t.same("python", vim.bo[editor_buf].filetype)
	t.same("acwrite", vim.bo[editor_buf].buftype)
	t.same(false, vim.bo[facade_buf].modifiable)
	t.same(true, vim.api.nvim_win_is_valid(session.runtime.editor_win))

	vim.api.nvim_buf_set_lines(editor_buf, 0, -1, false, {
		"value = 42",
		"print(value)",
		"",
	})

	editor.sync(editor_buf)

	t.same("value = 42\nprint(value)\n", code.source)
	t.same(true, session.dirty)
	t.same(false, vim.bo[facade_buf].modifiable)

	vim.cmd("undo")
	editor.sync(editor_buf)
	t.same("print('hello')\n\n", code.source)

	editor.close(editor_buf)

	t.same(nil, session.runtime.editor_buf)
	t.same(nil, session.runtime.editor_win)

	vim.api.nvim_buf_delete(facade_buf, { force = true })
end
