# Notebook plugin architecture

## Status

This document is the research and design baseline for rebuilding an `.ipynb` editor from scratch for `steckoverflow/nano-neovim`.

The reference implementation was reviewed at `ajbucci/ipynb.nvim` commit `9c06504`. The personal configuration was reviewed at `steckoverflow/nano-neovim` commit `c6e0eea`.

This is not a copy plan. The reference supplies useful behavior and edge cases, but the rebuild targets the user's current Neovim 0.12.4, native `vim.pack`, native `vim.lsp`, `mini.nvim`, and the Python tools already configured by the user.

## Product goal

Open an `.ipynb` file as an ordinary Neovim buffer that behaves like a notebook:

- navigate among code, Markdown, and raw cells;
- edit one cell in a normal Neovim buffer with native editing behavior;
- save without losing unknown notebook metadata;
- run code through a Jupyter kernel and display outputs;
- use the project's existing Python LSP configuration;
- fit nano-neovim's keymaps, statusline, picker, and package-management style.

The first usable release should prefer correctness and a small dependency surface over parity with every reference feature.

## Constraints and fit with nano-neovim

### Already present in the personal configuration

- Neovim 0.12.4 is the implementation and validation baseline. No compatibility layer for 0.10 or 0.11 is planned.
- Plugins are installed with native `vim.pack.add`.
- LSP is configured with native `vim.lsp.config` files in `lsp/`.
- `ty` and `ruff` are the Python language servers.
- Native 0.12.4 facilities replace old compatibility dependencies: `vim.pack.add` installs the plugin, `vim.lsp.enable` attaches configured clients, public `vim.lsp` APIs drive the shadow adapter, `vim.uv` handles timers/process-related utilities, and `vim.system` handles short-lived external commands such as kernel discovery.
- `mini.pick` can use the Neovim 0.12.3+ `vim.ui.select` preview-data interface when a richer cell or kernel preview is justified. The plugin will still call only `vim.ui.select`, keeping Mini as the configured implementation rather than a hard dependency.
- `nvim-treesitter` is already installed and starts parsers from `FileType` events.
- `mini.nvim` already provides notifications, completion, icons, snippets, and picking.
- Files format on save through a global `BufWritePre` autocmd.
- The Python interpreter currently visible in this environment contains `jupyter_client` and `nbformat`.

### Reference behavior that conflicts with or adds risk to this config

- The reference is roughly 11,600 lines of Lua plus a Python bridge and a custom Tree-sitter grammar.
- It globally replaces `vim.lsp` functions, client methods, `nvim_win_set_buf`, `nvim_win_set_cursor`, `vim._with`, and `vim.lsp.util.show_document`.
- It synthesizes `LspAttach` for buffers where a client is not actually attached.
- It modifies private/internal LSP change-tracking behavior.
- Its Python project declares Python 3.14, although the bridge itself uses no apparent 3.14-only runtime feature and the personal config currently uses a 3.13 interpreter.
- Its `nbformat` dependency is used by tests rather than the plugin runtime; Lua's JSON codec handles notebook I/O.
- It adds `nvim-web-devicons` and `snacks.nvim` even though nano-neovim already has `mini.icons` and does not otherwise require Snacks.
- `<C-c>` is used for interrupt in the reference but copies the whole file in nano-neovim.
- `<A-j>` / `<A-k>` are cell-move keys in the reference but line-move keys in nano-neovim.
- `<leader>k` is ordinary hover in nano-neovim, while the reference uses `<leader>k...` as a notebook command prefix.

These collisions will be resolved with buffer-local keymaps and a notebook prefix that does not disrupt the existing configuration.

## Mini.nvim integration policy

`mini.nvim` is already installed in nano-neovim, so it is the first UI ecosystem to reuse. The plugin should prefer Neovim's public interfaces and let the configured Mini modules implement them, rather than hard-coding Mini internals everywhere.

- **Icons:** use `MiniIcons.get('filetype', language)` or the same API through `require('mini.icons')`. Return the plain language/cell label when MiniIcons is not enabled. Do not add `nvim-web-devicons`, and do not use `MiniIcons.mock_nvim_web_devicons()` for our own code.
- **Notifications:** call `vim.notify`. nano-neovim's `mini.notify` setup already replaces that public API, while non-Mini configurations retain the native fallback.
- **Selection:** call `vim.ui.select` for kernels, cells, and similar choice lists. `mini.pick` already replaces that public API in nano-neovim and provides the desired UI without a direct plugin dependency.
- **Key discovery:** give every buffer-local mapping a useful `desc`; `mini.clue` discovers those descriptions automatically. No WhichKey-style registration is needed.
- **Completion and snippets:** preserve the real cell language filetype (`python`, `markdown`, etc.) so existing `mini.completion`, `mini.snippets`, and their filetype rules continue to apply. The later LSP adapter must supply completion from the shadow client explicitly; Mini is the presentation layer, not an LSP substitute.
- **Floating windows:** use native Neovim buffers/windows unless a Mini module provides a specific behavior that cannot be achieved cleanly with the public API.
- **Rich media:** Mini has no drop-in replacement for Snacks image rendering. Inline images therefore remain out of the initial implementation; MIME data stays preserved, and textual fallbacks or a later terminal-image backend can be added without adding Snacks.

The objective is one icon ecosystem and one interaction ecosystem, not a second UI stack inside the notebook plugin.

## Reference architecture

The reference uses a modal model:

1. A read-only **facade buffer** displays marker-delimited cells.
2. Pressing an edit key opens a separate **cell buffer** over the selected cell.
3. Cell changes are synchronized into the facade.
4. A hidden **shadow buffer** contains all code cells at the same line numbers as the facade; Markdown and raw cells become blank lines.
5. LSP requests made on the facade or cell buffer are globally rewritten toward the shadow buffer.
6. A long-lived Python process uses `jupyter_client` to own one kernel per notebook.
7. Kernel messages are sent back as newline-delimited JSON and rendered with extmarks.

This contains several good ideas worth retaining:

- line-stable facade-to-shadow projection for position mapping;
- stable notebook cell IDs for routing asynchronous output;
- a separate editing buffer for full Tree-sitter/LSP behavior;
- preservation of unknown notebook metadata;
- newline-delimited JSON between Neovim and Python;
- explicit degradation when optional rendering support is absent.

## Proposed architecture

```mermaid
flowchart TD
    User[User] <--> Facade[Notebook facade buffer]
    File[.ipynb JSON file] <--> Codec[Notebook codec]
    Codec <--> Session[Notebook session / canonical state]

    Facade --> CellLookup[Cell ranges and identity]
    CellLookup --> Session
    Facade --> Editor[Active cell buffer or float]
    Editor --> Session

    Session --> Projection[Facade projection]
    Projection --> Facade

    Session --> Shadow[Hidden line-stable source buffer]
    Shadow --> NativeLSP[Native vim.lsp clients]
    NativeLSP --> Ty[ty]
    NativeLSP --> Ruff[ruff]
    Adapter[LSP position and result adapter] <--> Shadow
    Adapter <--> Editor
    Adapter <--> Facade

    Session --> KernelControl[Kernel controller]
    KernelControl <--> Bridge[Python bridge process]
    Bridge <--> Jupyter[jupyter_client]
    Jupyter <--> Kernel[Jupyter kernel]

    KernelControl --> Output[Output normalization]
    Output --> Session
    Output --> Renderer[Extmark output renderer]
    Renderer --> Facade

    Session --> Metadata[Metadata and cell identity]
    Session --> Save[Save transaction]
    Save --> Codec

    Mini[mini.icons / pick / notify / clue / completion] -. public Neovim UI and filetype integration .-> Facade
    Mini -. standard UI behavior .-> Editor
    TS[nvim-treesitter] -. cell buffers now; facade grammar later .-> Editor
```

## Core design rules

### 1. The session model is authoritative

The in-memory notebook session owns:

- notebook metadata;
- ordered cells;
- stable cell IDs;
- cell types, sources, outputs, and execution counts;
- transient kernel state;
- buffer handles and positions;
- dirty state.

The visible facade and the active editor are projections of that model. The model must not depend on parsing visual border text to recover important cell metadata.

### 2. Unknown JSON must survive round trips

The codec preserves fields outside the plugin's immediate feature set, including:

- notebook-level metadata;
- cell metadata;
- attachments;
- output MIME bundles and metadata;
- widget and vendor-specific metadata;
- valid `nbformat` and `nbformat_minor` values.

Transient runtime fields such as buffer numbers, extmark IDs, and queued execution state are kept outside the serializable notebook model.

### 3. Stable IDs route asynchronous work

Every code path refers to a cell by notebook cell ID, not only by current list index. Kernel responses may arrive after a cell is moved or deleted. A missing ID means "drop the response", never "route it to the cell now at that index".

### 4. Editing has one source of truth at a time

While a cell editor is open, its buffer is the editable projection for that cell. Changes are applied to the session with a stable cell ID, then mirrored to the facade and shadow buffer.

Facade editing remains disabled. This avoids two simultaneous undo streams and prevents ordinary line commands from corrupting notebook structure.

### 5. Structural changes are explicit notebook operations

Insert, delete, move, cut, paste, and type conversion are commands operating on the session model. They are not simulated by allowing arbitrary edits in the facade text.

A small plugin-owned undo stack for structural operations may be added after basic persistence is correct. Per-cell text undo remains native Neovim undo in the editor buffer.

### 6. LSP uses an adapter, not global monkey patches

A hidden normal buffer represents the notebook as one source document:

- code cells retain their text;
- Markdown and raw cells retain line counts but use blank lines;
- the line projection matches the facade positions;
- the buffer name has the real language extension;
- the shadow buffer is placed in the notebook's project context without becoming the notebook itself.

The plugin will call clients attached to the shadow directly and translate cell-relative positions and returned locations. It will not replace global `vim.lsp`, Neovim API, internal `_changetracking`, or client methods.

The first LSP scope is deliberately bounded:

- diagnostics;
- hover;
- definition and references;
- rename;
- document/range formatting.

Completion and advanced LSP requests are added only after the position adapter has tests. Code actions remain deferred because an action may edit across cell boundaries or rewrite notebook structure.

The notebook's own buffer-local keymaps call this adapter. This is explicit integration instead of pretending that `ty` or `ruff` is attached to the displayed `.ipynb` buffer.

### 7. The kernel protocol stays small

The Python bridge is a long-lived job speaking newline-delimited JSON over stdin/stdout:

- Neovim commands: start, connect, execute, interrupt, restart, shutdown, optional inspect;
- Python events: ready, status, execution count, stream, result, display data, error, input request, and stopped.

The bridge uses `jupyter_client`. The Neovim side owns notebook-specific cell IDs, output state, display, and lifecycle. A bridge process must be stoppable when the notebook buffer unloads and Neovim exits.

The runtime dependency is `jupyter_client`. `nbformat` is test/fixture tooling unless a later validation requirement proves it is needed at runtime.

### 8. Output rendering degrades in layers

Phase 1 renders text, errors, and `text/plain` as virtual lines.

HTML, LaTeX, and images remain preserved in the notebook JSON and can be opened later or represented by a textual fallback. Inline images are not a first milestone because the current configuration has no image renderer and terminal image support would introduce another platform dependency.

### 9. Mini integrations use public APIs and degrade safely

The core notebook model and open/save path do not depend on Mini being globally present. nano-neovim does provide Mini, however, so normal use gets the integrated experience without installing another UI plugin.

- `mini.icons`: language and file icons, with text fallback if `_G.MiniIcons` is unavailable;
- `mini.notify`: reached only through `vim.notify`;
- `mini.pick`: reached only through `vim.ui.select`;
- `mini.clue`: reached automatically through mapping descriptions;
- `mini.completion` and `mini.snippets`: reached through normal editor-buffer filetypes and public completion behavior;
- `nvim-treesitter`: already present in this config, but the core editor must still open cells without it;
- `ty`, `ruff`: required only for their respective LSP capabilities;
- image terminal protocol: out of the initial release.

No `nvim-web-devicons` compatibility mock is needed because this plugin owns its icon calls. No Snacks replacement layer is required because the only Snacks-dependent features omitted initially are image transport/rendering and optional terminal-colorized inspection.

## Module boundaries

The final names can change, but responsibilities must remain narrow.

```text
lua/notebook/
  init.lua        setup, BufReadCmd/BufWriteCmd registration
  config.lua      validated options and keymap decisions
  session.lua     state registry and lifecycle
  codec.lua       .ipynb read/write and schema preservation
  facade.lua      facade projection, ranges, visual navigation
  editor.lua      active cell buffer and sync
  operations.lua  structural cell operations and model updates
  shadow.lua      hidden code projection and sync
  lsp.lua         explicit LSP requests and coordinate translation
  kernel.lua      bridge lifecycle and event routing
  output.lua      output normalization and extmark rendering
  commands.lua    buffer-local and global commands
  keymaps.lua     buffer-local keymaps for facade and editor
  health.lua      dependency and integration checks

python/
  kernel_bridge.py  Jupyter transport and message protocol

tests/
  codec_spec.lua
  operations_spec.lua
  shadow_spec.lua
  lsp_adapter_spec.lua
  kernel_bridge_spec.py
  integration_spec.lua
```

The code should not reproduce the reference's 1,000-line mixed-responsibility modules. A module split is useful only where it creates a testable boundary or prevents independent systems from depending on UI details.

## Runtime data flow

### Opening a notebook

```mermaid
sequenceDiagram
    participant N as Neovim
    participant C as Codec
    participant S as Session
    participant F as Facade
    participant H as Shadow/LSP

    N->>C: BufReadCmd path.ipynb
    C->>C: Decode JSON and normalize source arrays
    C->>S: Create session with preserved metadata
    S->>F: Render cells and place cell-range extmarks
    S->>H: Build code-only, line-stable shadow
    H->>H: Trigger native FileType/LSP attachment
    S->>F: Install buffer-local commands and keymaps
```

### Editing a cell

```mermaid
sequenceDiagram
    participant U as User
    participant F as Facade
    participant E as Cell editor
    participant S as Session
    participant H as Shadow/LSP

    U->>F: Enter edit at current cell
    F->>E: Open buffer with selected cell source
    loop Edit changes
        E->>S: Apply text for stable cell ID
        S->>F: Update matching facade range
        S->>H: Update matching shadow range
    end
    U->>E: Save or close
    E->>S: Flush final text
    S->>S: Mark notebook dirty
```

### Executing a cell

```mermaid
sequenceDiagram
    participant U as User
    participant N as Neovim session
    participant P as Python bridge
    participant J as Jupyter kernel

    U->>N: Execute current cell
    N->>P: execute(cell_id, source)
    P->>J: Jupyter execute_request
    J-->>P: status, stream, result, display, error
    P-->>N: Newline-delimited JSON events
    N->>N: Resolve cell by stable ID
    N->>N: Normalize and persist output
    N->>U: Render virtual lines and status
```

## Save and lifecycle guarantees

Before saving:

1. flush the open cell editor;
2. validate every cell still has a stable unique ID;
3. encode the serializable notebook model;
4. replace the target file atomically where supported;
5. clear dirty state only after a successful write.

On buffer unload:

1. stop pending UI timers;
2. close edit/output floats belonging to the session;
3. stop or detach the kernel according to user choice;
4. remove temporary or generated shadow resources;
5. unregister the session.

A notebook must never be silently converted to an empty or partial document after malformed JSON, failed writes, bridge crashes, or stale asynchronous output.

## Testing strategy

Testing starts before the visual layer becomes elaborate.

1. **Codec contract**: load representative nbformat notebooks, mutate one field, save, and verify source, metadata, attachments, outputs, and unknown fields.
2. **Position contract**: every code-cell character maps between facade, editor, and shadow deterministically.
3. **Identity contract**: moved/deleted cells cannot receive late output by index.
4. **Lifecycle contract**: bridge shutdown and buffer cleanup happen once.
5. **LSP adapter contract**: hover/definition/rename/format requests target the shadow coordinates and return display coordinates.
6. **Kernel transport contract**: chunked stdout, stderr, input requests, interrupt, and crash recovery are handled.
7. **Headless integration**: open, edit, save, execute, and close against a minimal config matching nano-neovim's native LSP setup.

## Dependency policy

### First milestone

Required by the plugin/runtime:

- Neovim 0.12.4 as the personal-config baseline;
- native Neovim JSON, jobs, `vim.uv`, extmarks, `vim.ui`/`vim.system`, and LSP APIs;
- Python available for execution;
- `jupyter_client` in the selected Python environment for kernel execution.

Already available from nano-neovim and reused, not bundled:

- `nvim-treesitter`;
- `mini.nvim`, especially Mini Icons, Notify, Pick, Clue, Completion, and Snippets;
- `ty` and `ruff`.

### Explicitly not added

- `nvim-lspconfig`;
- `nvim-web-devicons`;
- `snacks.nvim`;
- a generic image-rendering plugin;
- `nbformat` at plugin runtime;
- LazyVim/Lazy.nvim integration;
- a package manager for Python libraries beyond the user's environment choice;
- a custom facade Tree-sitter parser.

A custom parser should be considered only if basic facade highlighting is demonstrably insufficient. Cell edit buffers can immediately use the existing `python` or `markdown` parsers.

## Locked scope decisions

- **First implementation target:** Python. Session, cell, shadow, adapter, and kernel interfaces still carry an explicit language value so later languages do not require a model rewrite. The initial adapter enables the existing Python tools (`ty` and `ruff`), while execution defaults to the notebook's selected Python kernelspec.
- **Delivery order:** safe editor → LSP → kernel execution. Kernel work starts only after editing, diagnostics, and coordinate translation are reliable.
- **Rich content:** Markdown rendering and inline images are deferred. Their JSON/MIME data and metadata must survive edits and saves unchanged.
- **Notebook key prefix:** `<leader>n…`. A repository-wide search of nano-neovim shows no current `<leader>n` mapping or subgroup, so it is available. `<leader>k` remains Hover.
- **Cell editor:** use a centered native float for the first release. A seamless inline overlay is a later UX improvement, not part of the correctness milestone.

## Risks to solve before implementation

1. **Centered editor usability**: the first release intentionally uses the simpler centered float. Validate the workflow in daily use before considering the reference's seamless inline overlay.
2. **LSP navigation from a cell buffer**: the adapter must explicitly close or redirect the float and jump in the facade without replacing Neovim APIs.
3. **Format on save**: nano-neovim's global formatter must not treat the facade as a normal Python buffer. Notebook facade save must disable generic autoformat and use explicit notebook formatting only.
4. **Shadow project context**: the shadow needs a real project path and language extension so `ty` and `ruff` find `pyproject.toml`, imports, and local modules.
5. **Undo**: native undo inside the cell buffer and explicit structural operations need clear interaction. A global cross-cell undo system is not a first-milestone promise.
6. **Kernel environment**: execution Python, bridge Python, `ty`, and `ruff` may represent different environments. Diagnostics must show the selected project environment clearly in health/info output.
7. **Asynchronous output**: large streams and rapid updates require throttled redraw/coalescing so typing is not blocked.
8. **Save data safety**: atomic writes and tests against rich notebooks are mandatory before daily use.

## Recommended delivery scope

### Phase A: correct notebook editor

- read and write `.ipynb` safely;
- code, Markdown, and raw cells;
- facade navigation;
- centered cell editor;
- cell add/delete/move/type changes;
- native text undo in the editor;
- tests and health checks.

### Phase B: native LSP integration

- line-stable Python shadow;
- diagnostics, hover, definition/references, rename, and formatting;
- integration with nano-neovim's buffer-local LSP expectations;
- no global API replacement.

### Phase C: kernel execution

- bridge process;
- one kernel per notebook;
- execute/current/next;
- interrupt/restart/shutdown;
- blocking input;
- text/error/result output;
- clean teardown.

### Phase D: polish after daily use

- direct MiniPick enhancements beyond standard `vim.ui.select`, only if preview requirements justify them;
- statusline component using MiniIcons;
- folding;
- output copy float;
- `text/html` preview;
- inline images only if a terminal-protocol backend is desired; this is not supplied by Mini;
- multi-language kernels after Python behavior is stable;
- seamless inline cell overlay if centered editing proves limiting.

## Scope remaining open

The material choices are now locked. Remaining choices should emerge from tests and daily use rather than block the plan: exact final key suffixes, whether the cell selector gets a custom MiniPick preview, shadow-file placement, and whether structural undo is worth its complexity.
