local function copy_fixture(t, name)
	local source = vim.fs.joinpath(vim.env.NOTEBOOK_TEST_ROOT, "fixtures", name)
	local target = vim.fs.joinpath(t.temp_dir, name)
	assert(vim.uv.fs_copyfile(source, target))
	return target
end

return function(t)
	local codec = require("notebook.codec")
	local path = copy_fixture(t, "rich.ipynb")
	local document = assert(codec.read(path))
	local saved, save_error = codec.write(path, document)
	t.same(true, saved, tostring(save_error))
	local reloaded = assert(codec.read(path))
	t.same(document, reloaded)
	t.same("preserve", reloaded.unknown_notebook_field.future_format)
	t.same(42, reloaded.cells[2].metadata.vendor_data.keep)
	t.same("iVBORw0KGgo=", reloaded.cells[2].outputs[3].data["image/png"])
end
