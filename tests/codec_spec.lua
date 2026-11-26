local function copy_fixture(t, name)
	local source = vim.fs.joinpath(vim.env.NOTEBOOK_TEST_ROOT, "fixtures", name)
	local target = vim.fs.joinpath(t.temp_dir, name)

	assert(vim.uv.fs_copyfile(source, target))

	return target
end

return function(t)
	local codec = require("notebook.codec")
	local path = copy_fixture(t, "rich.ipynb")

	local document, load_error = codec.read(path)

	t.same(true, document ~= nil, tostring(load_error))
	t.same("table", type(document))
	t.same(3, #document.cells)

	t.same("# Example notebook\n\nText with a trailing newline.\n", document.cells[1].source)
	t.same("print('hello')\n\n", document.cells[2].source)
	t.same("", document.cells[3].source)

	t.same(true, document.metadata.vendor_extension.preserve_me, "notebook metadata was lost")
	t.same(42, document.cells[2].metadata.vendor_data.keep, "cell metadata was lost")
	t.same("preserve", document.unknown_notebook_field.future_format, "unknown notebook field was lost")

	local ids_path = copy_fixture(t, "ids-to-repair.ipynb")
	local repaired = assert(codec.read(ids_path))

	local seen = {}
	for _, cell in ipairs(repaired.cells) do
		t.same("string", type(cell.id))
		t.same(true, cell.id:match("^[%w_-]+$") ~= nil)
		t.same(nil, seen[cell.id], "duplicate cell ID")
		seen[cell.id] = true
	end

	local malformed_path = copy_fixture(t, "malformed.ipynb")
	local original = table.concat(vim.fn.readfile(malformed_path, "b"), "\n")

	local malformed, malformed_error = codec.read(malformed_path)

	t.same(nil, malformed)
	t.same(true, type(malformed_error) == "string")

	local after = table.concat(vim.fn.readfile(malformed_path, "b"), "\n")
	t.same(original, after, "malformed input changed on disk")
end
