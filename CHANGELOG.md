# Changelog

## 0.3.2 - 2026-12-30

- Wait for Tern to load the repository before it opens the review, so the review never opens on Tern's default branch before the checkout is read.

## 0.3.1 - 2026-12-30

- Keep the shown tab and focus when the command runs from a pane in another tab or session.
- Move the review to its tab through a hidden plugin action instead of a second `tern open`.
- Say on stderr when `origin/HEAD` is put back after an error.
- Document that detached HEAD is not supported.

## 0.3.0 - 2026-12-30

- Opens Tern's own branch review in a named tab instead of the plugin's own diff screen.
- `--base` points `origin/HEAD` at the chosen branch so Tern's review compares with it; `--restore` puts it back.
- The palette command is now **Review branch against…**.
- Removed `--print` and the plugin's host half.

## 0.2.0 - 2026-12-30

- The tab follows the layout of Tern's own review: one file's diff beside the list of changed files, with status badges and line counts.
- Split and unified layouts, and keys for moving between files.
- Clearer loading, empty and error states.

## 0.1.0 - 2026-12-30

- `base-diff` opens a live diff of a working tree against any base branch in a named tab.
- **Show branch diff** in the palette does the same for the focused pane.
