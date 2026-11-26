local root = assert(vim.env.NOTEBOOK_TEST_ROOT)
local tests_dir = vim.fs.joinpath(root, "tests")

local specs = vim.fs.find(function(name)
	return name:match("_spec%.lua$") ~= nil
end, {
	path = tests_dir,
	type = "file",
	limit = math.huge,
})

table.sort(specs)

local failed = 0

local function same(expected, actual, message)
	if not vim.deep_equal(expected, actual) then
		error(
			(message and message .. "\n" or "")
				.. "expected: "
				.. vim.inspect(expected)
				.. "\nactual: "
				.. vim.inspect(actual)
		)
	end
end

for _, spec_path in ipairs(specs) do
	local temp_dir = vim.fn.tempname()
	assert(vim.fn.mkdir(temp_dir, "p") == 1)

	local context = {
		temp_dir = temp_dir,
		same = same,
	}

	local ok, err = xpcall(function()
		local spec = assert(dofile(spec_path))
		assert(type(spec) == "function", "test must return a function")
		spec(context)
	end, debug.traceback)

	vim.fs.rm(temp_dir, { recursive = true, force = true })

	if ok then
		print("PASS " .. vim.fs.basename(spec_path))
	else
		failed = failed + 1
		io.stderr:write("FAIL " .. spec_path .. "\n" .. tostring(err) .. "\n")
	end
end

if failed > 0 then
	vim.cmd("cquit 1")
end

print(("Passed %d test file(s)"):format(#specs))
vim.cmd("qall!")
