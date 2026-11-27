local codec = require("notebook.codec")

local M = {}
local sessions = {}
local augroup = vim.api.nvim_create_augroup("NotebookSessions", { clear = true })

function M.get(buffer)
	return sessions[buffer]
end

function M.open(buffer, path)
	if not vim.api.nvim_buf_is_valid(buffer) then
		return nil, "invalid notebook buffer"
	end
	if sessions[buffer] then
		return nil, "buffer already owns a notebook session"
	end
	local document, read_error = codec.read(path)
	if not document then
		return nil, read_error
	end
	local session = {
		document = document,
		dirty = false,
		runtime = {
			facade_buf = buffer,
			path = path,
			cell_extmarks = {},
		},
	}
	sessions[buffer] = session
	vim.api.nvim_create_autocmd("BufUnload", {
		group = augroup,
		buffer = buffer,
		once = true,
		callback = function()
			sessions[buffer] = nil
		end,
	})
	return session
end

function M.mark_dirty(buffer)
	local session = sessions[buffer]
	if not session then
		return nil, "notebook session not found"
	end
	session.dirty = true
	return true
end

function M.save(buffer)
	local session = sessions[buffer]
	if not session then
		return nil, "notebook session not found"
	end
	local ok, saved, save_error = pcall(codec.write, session.runtime.path, session.document)
	if not ok then
		return nil, tostring(saved)
	end
	if not saved then
		return nil, save_error
	end
	session.dirty = false
	return true
end

function M.drop(buffer)
	sessions[buffer] = nil
end

return M
