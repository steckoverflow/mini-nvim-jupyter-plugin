local M = {}
local setup_done = false

function M.setup()
	if setup_done then
		return M
	end
	local sessions = require("notebook.session")
	local facade = require("notebook.facade")
	local group = vim.api.nvim_create_augroup("NotebookPlugin", { clear = true })
	vim.api.nvim_create_autocmd("BufReadCmd", {
		group = group,
		pattern = "*.ipynb",
		callback = function(event)
			local session, open_error = sessions.open(event.buf, event.match)
			if not session then
				vim.notify(open_error or "Failed to open notebook", vim.log.levels.ERROR)
				return
			end
			local rendered, render_error = facade.render(event.buf)
			if not rendered then
				sessions.drop(event.buf)
				vim.notify(render_error or "Failed to render notebook", vim.log.levels.ERROR)
			end
		end,
	})
	vim.api.nvim_create_autocmd("BufWriteCmd", {
		group = group,
		pattern = "*.ipynb",
		callback = function(event)
			local saved, save_error = sessions.save(event.buf)
			if not saved then
				vim.notify(save_error or "Failed to save notebook", vim.log.levels.ERROR)
			end
		end,
	})
	setup_done = true
	return M
end

return M
