# tern-base-diff

> [!NOTE]
> Tern 1.1.0 and later can do this without a plugin. Use the built-in command instead: `tern review --base develop --name "Checkout diff" ~/src/shop`. See `tern review --help`. This plugin is still useful on older versions.

A [Tern](https://github.com/stencil-hq/tern) plugin that opens Tern's own review of the checked-out branch against any base branch.

One command opens it in a tab, so a script or a coding agent can put the branch review in front of you:

```sh
base-diff ~/src/shop --base develop --name "Checkout diff"
```

The tab opens in the background and your focus stays where it is.

![Tern's review in a dark tab named Discounts: the diff of src/shop/cart.py beside the three changed files, comparing feature/discounts with develop](docs/screenshot.png)

## Install

```sh
tern plugin install github.com/aliefe04/tern-base-diff
```

To call `base-diff` from anywhere, link it into a directory on your `PATH`:

```sh
ln -s "$(tern plugin dir)/base-diff/bin/base-diff" ~/.local/bin/base-diff
```

Plugins run with your access. Read `bin/base-diff` and `window.luau` before you install.

## Use

From a Tern pane (a shell, a script or an agent running in Tern):

```
base-diff [DIR] [--base BRANCH] [--name TAB] [--focus]
base-diff --restore [DIR]
```

| Option | Meaning |
| --- | --- |
| `DIR` | Any folder in the working tree. Default: the current directory |
| `--base BRANCH` | A branch or tag. `develop` falls back to `origin/develop` when there is no local one. It points the repository's `origin/HEAD` at the chosen branch. Default: leave `origin/HEAD` as it is |
| `--name TAB` | Names the tab |
| `--focus` | Switches to the tab |
| `--restore` | Puts `origin/HEAD` back to what it was before the first `--base` |

It exits with 1 and a message when the folder is not a Git working tree, no branch is checked out, the base does not exist, or the two share no history. The error also comes back when Tern cannot open the review.

From the command palette: focus a pane in the repository, run **Review branch against…** and pick the base.

Each branch review gets one tab. Running the command again for the same branch updates the base and the name of that tab instead of opening another one.

## What it shows

- Tern's own review: one changed file's diff beside the list of changed files, with Tern's toolbar, source switcher and file list.
- Comments, reviewed marks, staging from a review, split or unified diff and the review keys, all as in a review opened from Tern's Git block.
- The checked-out branch against the merge base with the base branch. New commits show up on their own as refs move.
- The branch review covers committed changes. For staged and unstaged changes, switch the review's source to **Working tree**.

It follows your Tern theme, light or dark.

## Base branch and origin/HEAD

Tern's branch review compares with the branch `origin/HEAD` names, or with a pull request's base when `gh` finds one. Tern 1.0.7 gives plugins no way to set another base for a review.

So `--base` points the local ref `refs/remotes/origin/HEAD` at the chosen branch. Your working tree, index, commits and remotes do not change. `origin/HEAD` stays on that branch until the next `--base` or until `base-diff --restore` puts back the value it had before the first `--base`. All reviews of that repository read the same `origin/HEAD`, so one repository has one base at a time.

## Limits

- The review is Tern's, so it offers what Tern's review offers. Uncommitted changes appear only in the Working tree source, and the branch review never includes them.
- A branch must be checked out. Detached HEAD is not supported: `base-diff` says `no branch is checked out in ...` and changes nothing.
- The review tab opens in the session shown when the command runs, in the background, not always in the session of the pane that ran it.
- It only works in a Tern pane on the computer running Tern, not on a remote host.
- It needs `sh`, `tern` on `PATH` and Git 2.26 or newer. It was tested on macOS with Tern 1.0.7. Linux is untested, and Windows is not supported.

## Similar plugins

- [tern-branch-changes](https://github.com/maxtuzz/tern-branch-changes) lists a branch's uncommitted files and commits, and can discard changes. Pick it for a sidebar you work in. It opens from the palette.
- [tern-difftastic](https://github.com/MicroProofs/tern-difftastic) also opens from the command line, with structural diffs and AI help. It needs `difft`, `bun` and `rg`.
- [Tern Reviewr](https://github.com/AxelMrak/tern-reviewr) reviews uncommitted changes and sends comments to an agent.
- [tern-git-graph](https://github.com/AlessioBolpagni98/tern-git-graph) and [Better Tern](https://github.com/aparty1337/better-tern) cover history, commits and branches.
- [tern-worktrees](https://github.com/riicodespretty/tern-worktrees) manages worktrees.

## Development

```sh
tern plugin link .
tests/cli.sh
```

## License

MIT
