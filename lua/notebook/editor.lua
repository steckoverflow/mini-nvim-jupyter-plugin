local facade = require("notebook.facade")
local sessions = require("notebook.session")

local M = {}

local function find_cell(document, cell_id)
	for _, cell in ipairs(document.cells) do
		if cell.id == cell_id then
			return cell
		end
	end
end

local function filetype_for(session, cell)
	if cell.cell_type == "markdown" then
		return "markdown"
	end
	if cell.cell_type == "raw" then
		return "text"
	end
	local language_info = session.document.metadata.language_info
	local kernelspec = session.document.metadata.kernelspec
	return (language_info and language_info.name) or (kernelspec and kernelspec.language) or "text"
end
local function source_lines(source)
	return vim.split(source, "\n", {
		plain = true,
		trimempty = false,
	})
end

function M.sync(editor_buffer)
	if not vim.api.nvim_buf_is_valid(editor_buffer) then
		return nil, "invalid cell editor buffer"
	end
	local facade_buffer = vim.b[editor_buffer].notebook_facade_buf
	local cell_id = vim.b[editor_buffer].notebook_cell_id
	local session = facade_buffer and sessions.get(facade_buffer)
	if not session or not cell_id then
		return nil, "cell editor is not attached to a session"
	end
	local cell = find_cell(session.document, cell_id)
	if not cell then
		return nil, "cell no longer exists"
	end
	local lines = vim.api.nvim_buf_get_lines(editor_buffer, 0, -1, false)
	local source = table.concat(lines, "\n")
	if source ~= cell.source then
		cell.source = source
		sessions.mark_dirty(facade_buffer)
		local rendered, render_error = facade.render(facade_buffer)
		if not rendered then
			return nil, render_error
		end
	end
	return true
end

function M.save(editor_buffer)
	local synced, sync_error = M.sync(editor_buffer)
	if not synced then
		return nil, sync_error
	end
	local facade_buffer = vim.b[editor_buffer].notebook_facade_buf
	local saved, save_error = sessions.save(facade_buffer)
	if not saved then
		return nil, save_error
	end
	vim.bo[editor_buffer].modified = false
	return true
end

function M.close(editor_buffer)
	if not vim.api.nvim_buf_is_valid(editor_buffer) then
		return true
	end
	local facade_buffer = vim.b[editor_buffer].notebook_facade_buf
	local session = facade_buffer and sessions.get(facade_buffer)
	local synced, sync_error = M.sync(editor_buffer)
	if not synced then
		return nil, sync_error
	end
	local editor_window = session and session.runtime.editor_win
	if session and session.runtime.editor_buf == editor_buffer then
		session.runtime.editor_buf = nil
		session.runtime.editor_win = nil
		session.runtime.editor_cell_id = nil
	end
	if editor_window and vim.api.nvim_win_is_valid(editor_window) then
		vim.api.nvim_win_close(editor_window, true)
	end
	if vim.api.nvim_buf_is_valid(editor_buffer) then
		vim.api.nvim_buf_delete(editor_buffer, { force = true })
	end
	return true
end

function M.open(facade_buffer, line)
	local session = sessions.get(facade_buffer)
	if not session then
		return nil, "notebook session not found"
	end
	local cell = facade.current_cell(facade_buffer, line)
	if not cell then
		return nil, "no cell at cursor"
	end
	local existing = session.runtime.editor_buf
	if existing and vim.api.nvim_buf_is_valid(existing) then
		local closed, close_error = M.close(existing)
		if not closed then
			return nil, close_error
		end
	end
	local editor_buffer = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_name(editor_buffer, ("%s::%s"):format(session.runtime.path, cell.id))
	vim.b[editor_buffer].notebook_facade_buf = facade_buffer
	vim.b[editor_buffer].notebook_cell_id = cell.id
	vim.bo[editor_buffer].swapfile = false
	vim.bo[editor_buffer].buftype = "acwrite"
	vim.bo[editor_buffer].bufhidden = "wipe"
	vim.bo[editor_buffer].filetype = filetype_for(session, cell)
	local undolevels = vim.bo[editor_buffer].undolevels
	vim.bo[editor_buffer].undolevels = -1
	vim.api.nvim_buf_set_lines(editor_buffer, 0, -1, false, source_lines(cell.source))
	vim.bo[editor_buffer].undolevels = undolevels
	vim.bo[editor_buffer].modified = false
	local width = math.max(30, math.min(100, vim.o.columns - 8))
	local height = math.max(8, math.min(24, vim.o.lines - 6))
	local row = math.floor((vim.o.lines - height) / 2)
	local column = math.floor((vim.o.columns - width) / 2)
	local editor_window = vim.api.nvim_open_win(editor_buffer, true, {
		relative = "editor",
		row = row,
		col = column,
		width = width,
		height = height,
		style = "minimal",
		border = "rounded",
		title = (" %s · %s "):format(cell.cell_type, cell.id),
		title_pos = "center",
	})
	session.runtime.editor_buf = editor_buffer
	session.runtime.editor_win = editor_window
	session.runtime.editor_cell_id = cell.id
	vim.api.nvim_create_autocmd("BufUnload", {
		buffer = editor_buffer,
		once = true,
		callback = function()
			local active = sessions.get(facade_buffer)
			if active and active.runtime.editor_buf == editor_buffer then
				active.runtime.editor_buf = nil
				active.runtime.editor_win = nil
				active.runtime.editor_cell_id = nil
			end
		end,
	})
	vim.api.nvim_create_autocmd("BufWriteCmd", {
		buffer = editor_buffer,
		callback = function()
			local saved, save_error = M.save(editor_buffer)
			if not saved then
				vim.notify(save_error or "Failed to save notebook", vim.log.levels.ERROR)
			end
		end,
	})
	return editor_buffer
end

return M
