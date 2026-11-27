local sessions = require("notebook.session")

local M = {}
M.namespace = vim.api.nvim_create_namespace("NotebookFacade")

local function source_lines(source)
	local lines = vim.split(source, "\n", {
		plain = true,
		trimempty = false,
	})
	return #lines == 0 and { "" } or lines
end

function M.render(buffer)
	local session = sessions.get(buffer)
	if not session then
		return nil, "notebook session not found"
	end
	local lines = {}
	local positions = {}
	for _, cell in ipairs(session.document.cells) do
		positions[cell.id] = #lines
		lines[#lines + 1] = ("── %s · %s ──"):format(cell.cell_type, cell.id)
		vim.list_extend(lines, source_lines(cell.source))
		lines[#lines + 1] = "────────────────"
	end
	vim.bo[buffer].modifiable = true
	vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
	vim.api.nvim_buf_clear_namespace(buffer, M.namespace, 0, -1)
	session.runtime.cell_extmarks = {}
	for _, cell in ipairs(session.document.cells) do
		session.runtime.cell_extmarks[cell.id] =
			vim.api.nvim_buf_set_extmark(buffer, M.namespace, positions[cell.id], 0, { right_gravity = false })
	end
	vim.bo[buffer].filetype = "notebook"
	vim.bo[buffer].modifiable = false
	vim.bo[buffer].buftype = "acwrite"
	vim.bo[buffer].modified = false
	vim.b[buffer].disable_autoformat = true
	return true
end

function M.current_cell(buffer, line)
	local session = sessions.get(buffer)
	if not session then
		return nil
	end
	local row = (line or vim.fn.line(".")) - 1
	local selected
	for _, cell in ipairs(session.document.cells) do
		local mark = session.runtime.cell_extmarks[cell.id]
		local position = vim.api.nvim_buf_get_extmark_by_id(buffer, M.namespace, mark, {})
		if position[1] and position[1] <= row then
			selected = cell
		end
	end
	return selected
end

return M
