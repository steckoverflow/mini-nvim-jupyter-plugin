local function copy_fixture(t, name)
	local source = vim.fs.joinpath(vim.env.NOTEBOOK_TEST_ROOT, "fixtures", name)
	local target = vim.fs.joinpath(t.temp_dir, name)

	assert(vim.uv.fs_copyfile(source, target))
	return target
end

return function(t)
	local notebook = require("notebook")
	local facade = require("notebook.facade")
	local sessions = require("notebook.session")

	notebook.setup()

	local path = copy_fixture(t, "rich.ipynb")
	vim.cmd.edit(vim.fn.fnameescape(path))

	local buffer = vim.api.nvim_get_current_buf()
	local session = sessions.get(buffer)

	t.same(true, session ~= nil, "notebook session was not created")
	t.same("acwrite", vim.bo[buffer].buftype)
	t.same(false, vim.bo[buffer].modifiable)
	t.same("notebook", vim.bo[buffer].filetype)
	t.same(true, vim.b[buffer].disable_autoformat)

	local markdown = session.document.cells[1]
	local code = session.document.cells[2]

	local first_mark = session.runtime.cell_extmarks[markdown.id]
	local second_mark = session.runtime.cell_extmarks[code.id]

	t.same("number", type(first_mark))
	t.same("number", type(second_mark))

	local first_row = vim.api.nvim_buf_get_extmark_by_id(buffer, facade.namespace, first_mark, {})[1]

	local second_row = vim.api.nvim_buf_get_extmark_by_id(buffer, facade.namespace, second_mark, {})[1]

	t.same(markdown.id, facade.current_cell(buffer, first_row + 1).id)
	t.same(markdown.id, facade.current_cell(buffer, first_row + 2).id)
	t.same(markdown.id, facade.current_cell(buffer, second_row).id)
	t.same(code.id, facade.current_cell(buffer, second_row + 1).id)

	vim.api.nvim_buf_delete(buffer, { force = true })
end
