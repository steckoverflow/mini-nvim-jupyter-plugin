# Rebuild plan

## Purpose

Build a small Neovim notebook plugin for nano-neovim from scratch. The plugin will borrow behavior and edge cases from `ajbucci/ipynb.nvim`, but it will not copy the reference architecture or install its UI stack.

Implementation is guided by [`architecture.md`](architecture.md).

## Locked decisions

| Decision | Selected approach |
| --- | --- |
| Neovim | 0.12.4 baseline; no 0.10/0.11 compatibility layer |
| Package manager | Native `vim.pack` |
| LSP | Native `vim.lsp` and native configs from nano-neovim |
| First supported language | Python implementation, with language-explicit interfaces for future Jupyter kernels |
| Delivery order | Safe editor → LSP → kernel execution |
| Cell editor | Centered native floating window first |
| Rich Markdown/images | Preserve on save; rendering is deferred |
| UI integrations | `mini.icons`, `mini.notify`, `mini.pick`, `mini.clue`, completion/snippets through public APIs where possible |
| Excluded dependencies | No Snacks, nvim-web-devicons, nvim-lspconfig, Lazy.nvim, or runtime `nbformat` |
| Notebook key prefix | `<leader>n…` |
| Global monkey patches | None |

`<leader>n` is currently unused in `steckoverflow/nano-neovim` at the reviewed revision.

## How to execute this plan

Each phase is a separate teaching/implementation checkpoint. Do not begin the next phase until the acceptance criteria of the current one pass.

The order optimizes data safety first, then editor behavior, then LSP correctness, and only then kernel side effects.

---

## Phase 0 — Freeze contracts and test fixtures

### Work

- Define one canonical in-memory notebook model:
  - notebook JSON fields;
  - ordered cells;
  - stable cell IDs;
  - language and kernelspec metadata;
  - serialized data versus transient UI/runtime state.
- Keep these fields outside serialized notebook data:
  - buffer/window numbers;
  - extmark IDs;
  - LSP shadow handles;
  - job IDs;
  - execution queue state;
  - timers.
- Add representative fixtures covering:
  - code, Markdown, and raw cells;
  - string and array source forms;
  - empty/trailing lines;
  - attachments;
  - text, error, stream, execute-result, display-data, and image outputs;
  - rich notebook and cell metadata;
  - missing/duplicate cell IDs;
  - malformed JSON.
- Create a temporary-copy policy so every test edits a copy, never a committed fixture.

### Acceptance

- The fixtures and model contract are reviewed once.
- At least one fixture contains unknown/vendor fields that must survive a round trip.
- Malformed JSON has a defined failure behavior: notify and leave the original bytes untouched.

### Stop gate

Do not build UI until the serialization contract is written and fixtures are selected.

---

## Phase 1 — Headless test harness and minimum plugin loading

### Work

- Add a minimal Neovim test entrypoint that:
  - prepends only this plugin to `runtimepath`;
  - disables unrelated user configuration;
  - targets Neovim 0.12.4;
  - can optionally load the local nano-neovim package set for integration tests.
- Establish a single command for running all headless Lua and Python transport tests.
- Add assertion helpers and per-test temporary directories.
- Verify the plugin can expose `setup()` without opening a notebook.

### Dependencies

No new plugin dependency. Python is needed for later bridge tests only.

### Acceptance

- Tests start and exit non-interactively.
- A failing test returns a non-zero exit code.
- Running tests does not mutate the real nano-neovim configuration or user data.

### Stop gate

Continue only when the test command can be run on the actual Neovim 0.12.4 installation.

---

## Phase 2 — Safe notebook codec and session registry

### Work

- Implement `.ipynb` decode with `vim.json.decode`.
- Normalize each cell's `source` into one internal string without changing its meaning.
- Preserve all notebook-level, cell-level, attachment, output, and unknown fields.
- Preserve valid cell IDs; generate compliant IDs for missing or duplicate IDs.
- Encode code, Markdown, and raw cells using valid notebook format.
- Separate serializable notebook state from runtime state.
- Implement atomic save semantics where supported:
  1. encode and validate in memory;
  2. write a temporary sibling file;
  3. replace the original only after a complete write;
  4. clear dirty state only after success.
- Register one session per facade buffer and clean it up on unload.

### Tests

- String and array source round trips.
- Empty source and trailing newline behavior.
- Unknown metadata and MIME bundles.
- Missing/duplicate IDs.
- Invalid JSON leaves no new session and no rewritten file.
- Simulated write failure retains dirty state.
- Multiple notebooks use independent sessions.

### Acceptance

A rich notebook can be loaded, untouched, and saved with source/output/metadata fields semantically intact.

### Stop gate

No facade is built until codec safety passes on the selected fixtures.

---

## Phase 3 — Read-only facade and centered cell editor

### Work

- Register a `BufReadCmd` for `*.ipynb` and route it into the notebook session.
- Render a simple read-only facade with explicit cell headers/separators.
- Track each cell start with an extmark carrying the stable cell ID.
- Determine current cell by extmark position, never by parsing a line-number index.
- Add native navigation commands and buffer-local `MiniClue`-friendly mappings.
- Open the active cell in a centered native float:
  - filetype is the real language (`python` initially, `markdown` for Markdown cells, plain/raw as appropriate);
  - undo, motions, pairs, snippets, and Treesitter remain ordinary Neovim behavior;
  - the facade remains non-modifiable.
- Apply edits to the cell by stable ID and mark the notebook dirty.
- Mirror completed cell text into the facade while preserving unrelated extmarks.
- Close/reopen safely, including save from the editor.
- Set `vim.b.disable_autoformat` on the notebook facade so nano-neovim's generic format-on-save path does not reinterpret notebook display text.

### Initial notebook mappings

Exact suffixes remain adjustable, but the reserved namespace is:

| Mapping | Intent |
| --- | --- |
| `<leader>ne` | Edit current cell |
| `<leader>nj` | Pick/jump to a cell |
| `<leader>nn` | Next cell |
| `<leader>np` | Previous cell |
| `<Esc>` in editor | Close editor and return to facade |
| `<leader>w` | Save notebook through existing nano-neovim behavior |

### Tests

- Current-cell resolution at header/content/separator lines.
- Empty and multiline cells.
- Native editor undo and redo.
- Edit synchronization after line insertion/removal.
- Facade remains protected from direct mutation.
- Saving from either facade or editor writes the same session.

### Acceptance

A user can open, navigate, edit a Python or Markdown cell, use normal undo, save, reopen, and observe no content loss.

---

## Phase 4 — Structural notebook operations

### Work

- Implement model-first operations:
  - insert above/below;
  - delete;
  - move up/down;
  - convert code/Markdown/raw type;
  - cut/paste cells;
  - choose from a cell list.
- Re-render affected ranges and replace cell extmarks after structural changes.
- Use `vim.ui.select` for selection. nano-neovim's existing `mini.pick` supplies the UI.
- Use `vim.notify`. nano-neovim's existing `mini.notify` supplies presentation.
- Use `MiniIcons.get('filetype', language)` only when `MiniIcons` is enabled; otherwise use text labels.
- Add buffer-local mappings under `<leader>n` with useful descriptions so `mini.clue` displays them.
- Add global/buffer-local user commands after mappings are stable, not before.

### Suggested reserved mappings

| Mapping | Action |
| --- | --- |
| `<leader>na` | Add below |
| `<leader>nA` | Add above |
| `<leader>nd` | Delete current cell |
| `<leader>nm` | Move cell / choose movement |
| `<leader>nt` | Change cell type |

Avoid reusing `<leader>k`, `<C-c>`, `<A-j>`, or `<A-k>` globally.

### Tests

- Insert/delete in empty, first, middle, and last positions.
- Moving preserves ID, outputs, and metadata.
- Deleting an executing/moved cell cannot reroute a late result by index.
- At least one cell remains in the notebook.
- Type conversion updates serialized fields consistently.

### Acceptance

Structural operations are model-driven, undoable inside text editors where applicable, and safe to save. A global cross-cell undo stack is explicitly deferred unless daily use proves it necessary.

---

## Phase 5 — Line-stable shadow buffer

### Work

- Build a hidden normal buffer for the notebook language.
- Name it with the language extension (`.py` for the Python milestone) and a notebook-specific project-context path so native `root_markers` work.
- Project every facade line into the shadow:
  - code-cell content remains code;
  - Markdown/raw/header/separator lines become blank lines;
  - line count and byte columns remain predictable.
- Mask Python/IPython-only syntax that cannot be parsed as ordinary Python only when necessary (for example, shell or cell-magic lines), while retaining one shadow line per facade line.
- Sync cell text changes immediately into the shadow buffer without making the facade editable.
- Validate cleanup of named shadow buffers and any temporary files on unload.

### Tests

- Facade-to-shadow line mapping for every cell.
- Cell insert/delete/move rebuilds positions correctly.
- Text with Unicode verifies byte-column conversion rather than character counts.
- Magic-line masking preserves line count.
- Reopening the same notebook does not leak duplicate named buffers.

### Acceptance

A shadow buffer can represent the whole Python notebook with stable coordinates and a root-directory location acceptable to `ty` and `ruff`.

---

## Phase 6 — Native LSP adapter, no monkey patches

### Work

Implement an explicit adapter that uses public Neovim LSP APIs against the shadow buffer.

### 6A — Native clients and diagnostics

- Trigger the existing FileType/LSP machinery for the shadow buffer.
- Discover attached clients with `vim.lsp.get_clients({ bufnr = shadow_buf })`.
- Forward shadow diagnostics to the facade and cell editor with translated positions.
- Suppress diagnostics caused by known masked notebook syntax rather than hiding unrelated errors.
- Keep `<leader>k` as the existing nano-neovim Hover mapping in the user-facing buffers by routing that mapping through the adapter.
- Keep `gd` and the selected references/diagnostic mappings working explicitly.

### 6B — Requests from facade/editor

Support first:

- hover;
- definition;
- references;
- diagnostics;
- per-cell formatting.

For each request:

1. translate editor/facade position to shadow position;
2. ask the attached clients for the request;
3. translate returned ranges back to notebook coordinates;
4. for self-notebook targets, close/reuse the editor and navigate the facade;
5. for external project targets, open the real file with normal Neovim behavior.

No replacement of `vim.lsp.buf.*`, client methods, private change tracking, `nvim_win_set_*`, `vim._with`, or `show_document` is allowed.

### 6C — Rename and formatting

- Range-format individual code cells.
- Do not permit a formatter edit to cross a cell boundary.
- Apply edit ranges bottom-to-top.
- Keep the shadow synchronized after every applied edit.
- Add rename only with tests covering multiple cells and edits outside the notebook.
- Keep code actions deferred because they can introduce arbitrary cross-cell edits.

### 6D — Completion and Mini integration

Completion needs a prototype because Mini Completion discovers clients on the current buffer, while the notebook LSP client intentionally belongs to the hidden shadow buffer.

Try the smallest public integration first:

1. request completion from the shadow client explicitly;
2. translate item ranges to cell-relative coordinates;
3. present them through Neovim's completion API and Mini's normal insert-completion UI;
4. preserve snippet insertion and capability filtering.

Do not mark the editor as genuinely LSP-attached and do not monkey patch `vim.lsp.get_clients`. If the public completion route cannot preserve Mini snippets/resolution behavior, defer automatic completion and ship manual hover/navigation/diagnostics first.

### Tests

- Position translation in both directions.
- Hover on a symbol in each cell.
- Definition/reference targets in the same notebook and in an external file.
- Diagnostics land only on the intended code cell.
- Formatting cannot edit Markdown or adjacent cells.
- Rename across two code cells applies once and preserves outputs/metadata.
- Ordinary Python buffers outside notebooks retain unchanged LSP behavior.

### Acceptance

With nano-neovim's existing `ty` and `ruff`, a notebook code cell behaves usefully for diagnostics, hover, navigation, and formatting without altering global LSP behavior. This is the Gate B release checkpoint; kernel work starts only after it passes.

---

## Phase 7 — Jupyter bridge and kernel execution

### Work

- Add one Python bridge process per notebook.
- Require only `jupyter_client` for runtime execution.
- Discover Python in an explicit, reported order:
  1. command/config override;
  2. project virtual environment near the notebook;
  3. known selected Python;
  4. `python3`/`python` from `PATH`.
- Use newline-delimited JSON for commands and events.
- Implement initially:
  - start/connect;
  - kernel discovery;
  - execute cell;
  - interrupt/restart/shutdown;
  - status/busy updates;
  - stdin request/response;
  - `stream`, `execute_result`, `display_data`, and `error` events;
  - crash/exit notification.
- Route every asynchronous event by stable cell ID.
- Drop output for a deleted cell or ID that no longer exists.
- Coalesce streams and redraw on a throttle to avoid blocking editing.
- Stop/detach processes during buffer unload and Neovim exit.

### Tests

- Chunked JSON messages over stdout.
- stderr remains separate from protocol stdout.
- Input request and cancellation.
- Interrupt while busy.
- Bridge crash and restart.
- Output arrives after a move and still reaches the ID.
- Output arriving after deletion is discarded.
- Multiple notebooks use separate jobs and kernels.

### Acceptance

A user can execute, interrupt, restart, and shut down a Python kernel. Text/results/errors are persisted in valid notebook outputs, and late async messages cannot target the wrong cell.

---

## Phase 8 — Output and Mini-based UX

### Work

- Render streams, plain text results, and errors as extmarks/virtual lines.
- Strip or safely handle ANSI control sequences in errors.
- Add an output float for copying full text output.
- Preserve rich MIME bundles but show a concise fallback for HTML, LaTeX, widgets, and images.
- Add execution/count status to cell decoration.
- Use MiniIcons for notebook language/cell/status icons where available.
- Add a statusline component compatible with nano-neovim's custom statusline only after model state is stable.
- Use `vim.ui.select` previews for cells/kernels only if the extra preview data materially improves the workflow; otherwise keep plain items.
- Add `:checkhealth notebook` checks for:
  - Neovim 0.12.4;
  - Treesitter parser availability (informational);
  - `ty` and `ruff` availability;
  - selected Python;
  - `jupyter_client` availability;
  - writable shadow location;
  - Mini availability and enabled UI modules.

### Acceptance

Useful text output is visible and copyable. Missing optional UI/media support degrades to text without preventing notebook load, edit, or save.

---

## Phase 9 — nano-neovim integration through native `vim.pack`

### Work

- Publish or make the plugin repository available at a stable Git source.
- Add a small `lua/plugins/ipynb.lua`-style integration to nano-neovim.
- Load it from the existing `lua/config/pack.lua` plugin loader.
- Install with `vim.pack.add`, matching the package style already used by the config.
- Pin the initial source revision in `nvim-pack-lock.json` after behavior is verified.
- Add only configuration specific to this user:
  - `<leader>n…` mappings/overrides;
  - Python interpreter policy;
  - workspace/temp shadow choice;
  - future output/rendering toggles.
- Do not add `mini.nvim`, `nvim-treesitter`, Snacks, web-devicons, nvim-lspconfig, or another package manager again; they are already present or intentionally excluded.

### Acceptance

A clean checkout of nano-neovim installs the plugin through native `vim.pack`, starts without warnings, and opens a notebook under the real configuration.

---

## Phase 10 — Real-world verification and release

### Manual checklist in nano-neovim

- Open an existing notebook and inspect the facade.
- Edit code and Markdown cells with normal undo.
- Insert, move, delete, and change cell type.
- Save and reopen; compare with Python `nbformat` as a test-only validator.
- Confirm `ty` and `ruff` diagnostics and navigation on code cells.
- Confirm generic Python files still use nano-neovim's LSP mappings normally.
- Start a Python kernel, execute a cell, interrupt, restart, and inspect text output.
- Delete/move a cell while output is pending to test stable ID routing.
- Close the buffer and confirm bridge/shadow cleanup.
- Run `:checkhealth notebook`.
- Start Neovim with and without plugins to catch startup regressions.

### Release criteria

- `architecture.md` reflects actual implementation.
- Help/documentation covers keymaps, commands, limitations, and environment selection.
- No tests silently skip required codec, mapping, LSP, or teardown assertions.
- `jupyter_client` is documented as execution-only; opening/editing without it still works.
- No global API wrappers or private Neovim LSP hooks exist.
- Native `vim.pack` installation is reproducible.

---

## Deferred backlog

Do these only after daily use demonstrates value:

1. Markdown renderer integration.
2. Inline image transport/rendering with a terminal backend.
3. Seamless inline-overlap cell editor.
4. Direct MiniPick source with custom cell preview.
5. Global cross-cell/structural undo.
6. Code actions.
7. Multi-language LSP and kernel adapters.
8. Custom Tree-sitter facade grammar.
9. Kernel completion/inspection UI beyond basic execution.
10. Advanced hierarchy, semantic-token, and document-link LSP requests.

## Current next action

Start **Phase 1**: establish the minimal test harness and a no-op `setup()` load test. No notebook I/O or UI implementation should begin before that command succeeds on your Neovim 0.12.4 installation.
