local root = assert(vim.env.NOTEBOOK_TEST_ROOT)

-- NOTE: explain these settings
vim.opt.runtimepath:prepend(root)
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.undofile = false

local extra_packpath = vim.env.NOTEBOOK_TEST_PACKPATH
if extra_packpath and extra_packpath ~= "" then
	vim.opt.packpath:prepend(extra_packpath)
end
