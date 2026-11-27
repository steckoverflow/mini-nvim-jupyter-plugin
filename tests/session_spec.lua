local function copy_fixture(t, name)
	local source = vim.fs.joinpath(vim.env.NOTEBOOK_TEST_ROOT, "fixtures", name)
	local target = vim.fs.joinpath(t.temp_dir, name)

	assert(vim.uv.fs_copyfile(source, target))
	return target
end

return function(t)
	local codec = require("notebook.codec")
	local sessions = require("notebook.session")

	local path = copy_fixture(t, "rich.ipynb")
	local buffer = vim.api.nvim_create_buf(false, true)

	local session, open_error = sessions.open(buffer, path)

	t.same(true, session ~= nil, tostring(open_error))
	t.same(session, sessions.get(buffer))
	t.same(path, session.runtime.path)
	t.same(false, session.dirty)

	session.document.cells[1].source = "# Changed\n"
	sessions.mark_dirty(buffer)
	t.same(true, session.dirty)

	local original_write = codec.write
	codec.write = function()
		return nil, "simulated write failure"
	end

	local saved, save_error = sessions.save(buffer)
	t.same(nil, saved)
	t.same("simulated write failure", save_error)
	t.same(true, session.dirty, "failed save cleared dirty state")

	codec.write = original_write

	local saved_after_retry = assert(sessions.save(buffer))
	t.same(true, saved_after_retry)
	t.same(false, session.dirty)

	local second_buffer = vim.api.nvim_create_buf(false, true)
	local second_path = copy_fixture(t, "ids-to-repair.ipynb")
	local second_session = assert(sessions.open(second_buffer, second_path))

	t.same(3, #session.document.cells)
	t.same(3, #second_session.document.cells)
	t.same("code-main", session.document.cells[2].id)
	t.same("first = 1", second_session.document.cells[1].source)

	local malformed_buffer = vim.api.nvim_create_buf(false, true)
	local malformed_path = copy_fixture(t, "malformed.ipynb")
	local rejected, reject_error = sessions.open(malformed_buffer, malformed_path)

	t.same(nil, rejected)
	t.same("string", type(reject_error))
	t.same(nil, sessions.get(malformed_buffer))

	vim.api.nvim_buf_delete(buffer, { force = true })
	t.same(nil, sessions.get(buffer), "session survived buffer unload")
end
