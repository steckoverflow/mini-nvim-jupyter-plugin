# Test fixtures

Committed fixtures are read-only inputs.

Each test must copy a fixture into its own temporary directory before changing
it. Tests must never edit files in this directory.

## Fixtures

- `rich.ipynb`: unknown fields, rich metadata, all cell types, source forms,
  trailing newlines, attachments, and representative outputs.
- `ids-to-repair.ipynb`: missing and duplicate IDs that require repair.
- `malformed.ipynb`: invalid JSON. Loading must fail without creating a
  session or changing the file.

`ids-to-repair.ipynb` intentionally violates the unique-ID rule. The rule
cannot be expressed by the JSON Schema and is enforced by the codec.
