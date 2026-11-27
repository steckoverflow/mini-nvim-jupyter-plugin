local function copy_fixture(t, name)
	local source = vim.fs.joinpath(vim.env.NOTEBOOK_TEST_ROOT, "fixtures", name)
	local target = vim.fs.joinpath(t.temp_dir, name)

	assert(vim.uv.fs_copyfile(source, target))
	return target
end

return function(t)
	local notebook = require("notebook")
	local codec = require("notebook.codec")
	local editor = require("notebook.editor")
	local facade = require("notebook.facade")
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

	vim.api.nvim_buf_set_lines(editor_buf, 0, -1, false, {
		"saved_from_editor = 42",
		"",
	})

	vim.cmd.write()

	t.same(false, session.dirty)
	t.same(false, vim.bo[editor_buf].modified)
	t.same("saved_from_editor = 42\n", assert(codec.read(path)).cells[2].source)

	vim.api.nvim_buf_set_lines(editor_buf, 0, -1, false, {
		"saved_from_facade = 42",
		"",
	})

	assert(editor.close(editor_buf))
	t.same(true, session.dirty)

	vim.api.nvim_set_current_buf(facade_buf)
	vim.cmd.write()

	t.same(false, session.dirty)
	t.same("saved_from_facade = 42\n", assert(codec.read(path)).cells[2].source)

	vim.api.nvim_buf_delete(facade_buf, { force = true })
end
