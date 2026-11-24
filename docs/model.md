# Notebook model

The plugin has three distinct models.

## Wire document

`NotebookWire` is the decoded `.ipynb` representation. It follows
`schemas/notebook.schema.json`.

Its cell source may be either a string or an array of strings. IDs may be
missing because older notebooks must remain loadable.

## Canonical notebook model

`NotebookModel` is the serializable state owned by a session.

After decoding:

- every cell has a valid unique ID;
- every cell source is one Lua string;
- arrays are joined without inserting new characters;
- unknown fields remain in their original containing table;
- no Neovim runtime state is present.

## Runtime session

`NotebookSession` contains the canonical model plus transient Neovim state.

Only `document` is serialized. Everything under `runtime` is discarded when
the session ends.

## Model separation

| Field | Serializes to `.ipynb` |
| --- | --- |
| `document` | Yes |
| `dirty` | No |
| `runtime` | No |
| Buffer/window IDs | No |
| Extmarks | No |
| Shadow handles | No |
| Job IDs | No |
| Timers and queues | No |

## Lua annotations

```lua
---@alias NotebookSource string|string[]

---@class NotebookWireCell
---@field cell_type "code"|"markdown"|"raw"
---@field id string?
---@field source NotebookSource
---@field metadata table
---@field execution_count integer?
---@field outputs table[]?
---@field attachments table?

---@class NotebookWire
---@field nbformat 4
---@field nbformat_minor integer
---@field metadata table
---@field cells NotebookWireCell[]

---@class NotebookCell
---@field id string
---@field cell_type "code"|"markdown"|"raw"
---@field source string
---@field metadata table
---@field execution_count integer?
---@field outputs table[]?
---@field attachments table?

---@class NotebookDocument
---@field nbformat 4
---@field nbformat_minor integer
---@field metadata table
---@field cells NotebookCell[]

---@class NotebookRuntime
---@field facade_buf integer?
---@field facade_win integer?
---@field editor_buf integer?
---@field editor_win integer?
---@field shadow_buf integer?
---@field cell_extmarks table<string, integer>
---@field job_id integer?
---@field execution_queue table[]
---@field timers table[]

---@class NotebookSession
---@field document NotebookDocument
---@field runtime NotebookRuntime
---@field dirty boolean
