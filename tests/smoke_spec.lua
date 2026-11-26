return function(t)
	t.same(1, vim.fn.isdirectory(t.temp_dir), "test temp directory missing")

	local loaded, notebook = pcall(require, "notebook")
	t.same(true, loaded, tostring(notebook))
	t.same("table", type(notebook))
	t.same("function", type(notebook.setup))

	local setup_ok, setup_error = pcall(notebook.setup, {})
	t.same(true, setup_ok, tostring(setup_error))
end
