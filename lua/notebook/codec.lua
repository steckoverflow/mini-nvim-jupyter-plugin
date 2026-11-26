local M = {}
local used_ids = {}

local function make_id()
	local id
	repeat
		id = vim.fn.rand() .. "-" .. vim.fn.rand()
	until not used_ids[id]
	used_ids[id] = true
	return id
end

local function normalize_source(source)
	if type(source) == "string" then
		return source
	end
	if type(source) == "table" then
		return table.concat(source)
	end
	error("cell source must be a string or string array")
end

local function normalize_document(document)
	assert(type(document) == "table", "notebook root must be an object")
	assert(type(document.cells) == "table", "notebook cells must be an array")
	used_ids = {}
	for _, cell in ipairs(document.cells) do
		cell.source = normalize_source(cell.source)
		if type(cell.id) ~= "string" or cell.id == "" or used_ids[cell.id] then
			cell.id = make_id()
		else
			used_ids[cell.id] = true
		end
	end
	return document
end

function M.read(path)
	local ok, json = pcall(vim.fn.readblob, path)
	if not ok then
		return nil, tostring(json)
	end
	local decoded_ok, document = pcall(vim.json.decode, json)
	if not decoded_ok then
		return nil, tostring(document)
	end
	local normalize_ok, normalized = pcall(normalize_document, document)
	if not normalize_ok then
		return nil, tostring(normalized)
	end
	return normalized
end

local function validate_document(document)
	assert(type(document) == "table", "notebook root must be an object")
	assert(document.nbformat == 4, "only notebook format 4 is supported")
	assert(type(document.metadata) == "table", "metadata must be an object")
	assert(type(document.cells) == "table", "cells must be an array")
	for _, cell in ipairs(document.cells) do
		assert(type(cell.id) == "string", "cell ID must be a string")
		assert(type(cell.source) == "string", "cell source must be a string")
		assert(cell.cell_type == "code" or cell.cell_type == "markdown" or cell.cell_type == "raw", "invalid cell type")
	end
end

function M.encode(document)
	local ok, result = pcall(function()
		validate_document(document)
		return vim.json.encode(document)
	end)
	if not ok then
		return nil, tostring(result)
	end
	return result
end

function M.write(path, document)
	local json, encode_error = M.encode(document)
	if not json then
		return nil, encode_error
	end
	local temp_path = ("%s.tmp-%d-%d"):format(path, vim.uv.os_getpid(), vim.uv.hrtime())
	local write_result = vim.fn.writefile({ json }, temp_path, "b")
	if write_result ~= 0 then
		vim.uv.fs_unlink(temp_path)
		return nil, "failed to write temporary notebook file"
	end
	local renamed, rename_error = vim.uv.fs_rename(temp_path, path)
	if not renamed then
		vim.uv.fs_unlink(temp_path)
		return nil, tostring(rename_error)
	end
	return true
end

return M
