# tern-base-diff

A [Tern](https://github.com/stencil-hq/tern) plugin that shows what a branch changed since any base branch, in a tab that stays up to date.

One command opens it, so a script or a coding agent can put the diff in front of you:

```sh
base-diff ~/src/shop --base develop --name "Checkout diff"
```

The tab opens in the background and your focus stays where it is.

![A dark tab named Discounts showing feature/discounts against develop: the diff of src/shop/cart.py on the left and the five changed files on the right](docs/screenshot.png)

## Install

```sh
tern plugin install github.com/aliefe04/tern-base-diff
```

To call `base-diff` from anywhere, link it into a directory on your `PATH`:

```sh
ln -s "$(tern plugin dir)/base-diff/bin/base-diff" ~/.local/bin/base-diff
```

Plugins run with your access. Read `bin/base-diff`, `host.luau` and `window.luau` before you install.

## Use

From a shell, a script or an agent:

```
base-diff [DIR] [--base BRANCH] [--name TAB] [--focus]
```

| Option | Meaning |
| --- | --- |
| `DIR` | Any folder in the working tree. Default: the current directory |
| `--base BRANCH` | A branch, tag or commit. `develop` falls back to `origin/develop` when there is no local one. Default: origin's default branch, else `main` or `master` |
| `--name TAB` | Names the tab |
| `--focus` | Switches to the tab |
| `--print` | Prints the branch, the base and the patch instead of opening a tab |

It exits with 1 and a message when the folder is not a Git working tree, the base does not exist, or the two share no history.

From the command palette: focus a pane in the repository, run **Show branch diff** and pick the base.

Each working tree gets one tab. Opening it again updates the base and the name of the tab you have.

## What it shows

- The working tree against the merge base of `HEAD` and the base branch. Committed, staged, unstaged and untracked changes are all in one diff. Ignored files are left out.
- The real checkout. Nothing is copied, and the repository's settings and index are not changed.
- Changes as they happen. It runs Git again about every two seconds, or less often in a repository where Git is slow.
- One file at a time, next to the list of changed files. In a narrow pane the list sits above the diff.
- Files with more than 5,000 changed lines wait for a click on **Show diff**.

It follows your Tern theme, light or dark.

| Key | Does |
| --- | --- |
| `j` `k`, or `↓` `↑` | Next and previous file |
| `s` | Switches between split and unified |
| `g` | Opens Tern's own Git block beside the diff, for staging and commits |
| `r` | Refreshes now |

## Why not Tern's own review

Tern's branch review compares with the branch `origin/HEAD` names. A plugin cannot choose another base for it or open it, as of Tern 1.0.7. It also leaves uncommitted changes out of the branch view. This plugin draws its own view with Tern's diff element instead.

## Limits

- It only shows the diff. There is no staging or commenting.
- It works on repositories on the computer running Tern, not on remote hosts.
- Git output past 16 MiB is cut.
- It needs `sh` and Git 2.26 or newer. It was tested on macOS with Tern 1.0.7. Linux is untested, and Windows is not supported.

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
