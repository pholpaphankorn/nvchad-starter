# My Neovim config

Personal configuration forked from [NvChad starter](https://github.com/NvChad/starter).
NvChad itself is installed as a plugin by `init.lua`.

## Install on another computer

Install Git and the prerequisites in the [NvChad installation guide](https://nvchad.com/docs/quickstart/install/).
If `~/.config/nvim` already exists, move it to a backup location first.

```sh
git clone https://github.com/pholpaphankorn/nvchad-starter.git ~/.config/nvim
cd ~/.config/nvim
git remote add upstream https://github.com/NvChad/starter.git
nvim
```

Allow the first launch to install plugins, then run these commands inside Neovim:

```vim
:Lazy restore
:MasonInstallAll
:TSInstallAll
```

`lazy-lock.json` records plugin revisions; keep it committed so `:Lazy restore`
can restore the same versions on another computer. See the [lazy.nvim lockfile guide](https://lazy.folke.io/usage/lockfile).

`lua/configs/mason.lua` lists the tools to install: `lua-language-server`,
`html-lsp`, `css-lsp`, `basedpyright`, `typescript-language-server`, `eslint-lsp`,
`stylua`, `ruff`, `prettier`, `debugpy`, `js-debug-adapter`, `clangd`,
`clang-format`, `codelldb`, and `neocmakelsp`.
`lua/chadrc.lua` connects this list to NvChad's built-in `:MasonInstallAll`
command, which installs missing tools when run. No extra installer plugin or
startup installation is needed. NvChad also detects tools from the LSP,
Conform, and nvim-lint configuration. Add tools installed manually through
`:Mason` to this list if they should be restored on another computer.

`lua/configs/lspconfig.lua` enables language servers, while
`lua/configs/conform.lua` selects formatters and enables formatting on save.
`lua/configs/treesitter.lua` lists the parsers installed by `:TSInstallAll`.
`lua/plugins/init.lua` connects these configuration files to their plugins.

Keep these configuration files and `lazy-lock.json` in Git. The lockfile pins
plugin revisions; it does not pin Mason tool versions. Specific tool versions
can be declared in the Mason tool list when needed. Downloaded tools, compiled
parsers, and plugin checkouts are installed separately on each computer.

## Autosave

Autosave is enabled by default when Neovim starts. In normal mode, press
`Space u a` to toggle it for the current session. A notification shows whether
autosave is now enabled or disabled. When enabled, edited files are saved on
leaving insert mode, leaving a buffer, or losing Neovim focus.

## Message history

Press `Space u m` in normal mode to copy `:messages` into a new scratch buffer,
shown as a file tab in NvChad. You can scroll, search, and copy the output.
The buffer contains a snapshot; press the shortcut again for current messages.
Use `:bd` to close it. It does not prompt to save.

## Code folding

Folding uses the attached language server when it supports folding ranges,
otherwise the installed Tree-sitter parser and its folding query. Files without
either use indentation. This uses [Neovim's native folding support](https://neovim.io/doc/user/lsp/#vim.lsp.foldexpr()),
so no additional plugin is needed. Files start with all folds open.

These shortcuts work in normal mode:

| Shortcut | Action |
| --- | --- |
| `zM` / `zR` | Close / open all folds |
| `zc` / `zo` | Close / open the fold under the cursor |
| `za` | Toggle the fold under the cursor |
| `zm` / `zr` | Fold one level more / less |

Folding updates when a language server attaches or detaches and applies to each
split showing the file. Diff windows retain their own folding behavior.
To add language support, install its parser with `:TSInstall <language>` or
configure a language server in `lua/configs/lspconfig.lua`.

## Git shortcuts

These shortcuts work in normal mode; `<leader>` is `Space`.

| Shortcut | Action |
| --- | --- |
| `]c` / `[c` | Next / previous changed hunk; counts such as `3]c` are supported |
| `<leader>hp` | Preview the current hunk |
| `<leader>hi` | Preview the current hunk inline, including deleted lines |
| `<leader>hs` | Stage the current hunk, or unstage it when only staged changes are present |
| `<leader>tw` | Toggle word-level difference highlighting (disabled on startup) |
| `<leader>hd` | Diff the current file against the index |
| `<leader>gd` | Open the repository diff against `HEAD` |
| `<leader>gc` | Start `:Gitsigns diff ` to enter branches or commits |
| `<leader>gg` | Open `git log --oneline --graph --decorate --all` in a terminal in a new tab |
| `<leader>gl` | Diff the latest commit against its parent (`:Gitsigns diff HEAD~1..HEAD`) |
| `<leader>gp` | Compare the current branch against `origin/main` using the merge base |

In visual mode, `Space h s` stages only the selected lines, allowing partial-hunk
staging. Selecting staged lines with no overlapping unstaged changes unstages
them instead. When staged and unstaged edits overlap, staging takes precedence.

The `ih` text object selects a hunk in visual and operator-pending modes: use
`vih` to select a hunk or `yih` to copy its current buffer lines.

Use `Space t w` to turn word-level differences on or off for the current session.
Restarting Neovim returns them to disabled.

To review a PR, fetch from `origin`, check out its branch, then press `Space g p`.
This runs `:Gitsigns diff origin/main...HEAD`, showing committed changes since
the branches' common ancestor. Uncommitted edits are excluded. For a PR targeting
another branch, use `Space g c` and enter, for example, `origin/develop...HEAD`.
You can also enter `main..feature` to compare branch tips or `abc123..def456`
to compare specific commits.

Press `Space g g` to see the commit graph across all local and remote-tracking
branches. If Git opens a pager, press `i` to send terminal input, then `q` to
quit the pager. Use NvChad's `Ctrl-x` to return to normal mode and `:q` to close
the graph tab.

In a diff window, `]c` and `[c` keep Neovim's built-in diff navigation.
NvChad's existing `Space h` shortcut still opens a horizontal terminal after
the mapping timeout; longer `Space h …` shortcuts select the Git actions above.

Gitsigns shows blame information for the current line as virtual text by default.
Use `:Gitsigns toggle_current_line_blame` to toggle it for the current session.

## Python debugging

Mason installs `debugpy`, the Python debug adapter. The `nvim-dap` plugin connects
Neovim to it. This setup uses nvim-dap's built-in console and variable/stack
viewers, with no additional debugger UI plugins; an error float and status-line
module (below) cover exceptions and session state.

Restart Neovim after pulling this configuration and let Lazy install `nvim-dap`.
On another computer, run `:Lazy restore` and `:MasonInstallAll` first.
The entry point is `lua/configs/dap.lua`; Python settings live in
`lua/configs/dap/python.lua` and JavaScript/TypeScript settings in
`lua/configs/dap/javascript.lua`, and C/C++ settings in `lua/configs/dap/cpp.lua`.
Shortcuts are in `lua/plugins/dap.lua`. It loads when opening Python,
JavaScript, TypeScript (including JSX/TSX), C, or C++ files, or when using a
debug shortcut.

Start Neovim from your Python project's root directory (`cd /path/to/project &&
nvim main.py`), or use `:cd /path/to/project` inside Neovim. That directory is
the program's working directory and is added to `PYTHONPATH`, so a script in a
subfolder can `import package.module` from the project root. The interpreter is selected in this order:

1. An activated virtual environment (`VIRTUAL_ENV`, then `CONDA_PREFIX`). Activate
   it in your shell **before** starting Neovim.
2. `.venv/bin/python` or `venv/bin/python` in Neovim's working directory.
3. `python3`, then `python`, from `PATH`.

Install your project's dependencies in that interpreter. Mason's separate Python
only runs the adapter; your project environment does not need its own debugpy.

### First debug session

Save this as `main.py` in a project directory:

```python
def total_price(price, quantity):
    total = price * quantity
    return total


result = total_price(12, 3)
print(result)
```

1. Open the file and save your edits with `:w` before debugging.
2. Put the cursor on `result = total_price(12, 3)` and press `Space d b` to set a
   breakpoint. A breakpoint pauses execution **before** that line runs.
3. Press `Space d c` to launch the current file. Execution pauses at the breakpoint.
4. Press `Space d i` to enter `total_price`, then `Space d o` to execute the
   multiplication. Put the cursor on `total` and press `Space d h` to inspect it;
   it should be `36`. Use `Space d v` to see all local variables.
5. Close the floating viewer with `:q`, then press `Space d c` to finish. Program
   output appears in a terminal split; `input()` also works there.

These shortcuts work in normal mode; `<leader>` is `Space`:

| Shortcut | Action |
| --- | --- |
| `<leader>db` | Toggle a breakpoint on the current line |
| `<leader>dB` | Set a conditional breakpoint, such as `quantity > 2` |
| `<leader>dc` | Start debugging the current file, or continue to the next breakpoint |
| `<leader>do` | Step over: execute the next line without entering function calls |
| `<leader>di` | Step into a function call |
| `<leader>dO` | Step out: finish the current function and return to its caller |
| `<leader>dh` | Inspect the expression under the cursor while paused |
| `<leader>dv` | Show variables and scopes while paused |
| `<leader>df` | Show stack frames; press Enter on a frame to inspect its caller |
| `<leader>dr` | Toggle the debug console (REPL) |
| `<leader>dl` | Run the last debug configuration again |
| `<leader>dt` | Terminate the debug session (the exception report is kept) |
| `<leader>de` | Show the latest exception report, or the program's terminal output after a failed exit |
| `<leader>dE` | Toggle pausing on every raised exception, caught ones included |
| `<leader>dS` | List debug sessions and focus a live one |

In the console, press `i`, type an expression such as `price * quantity`, then
press Enter to evaluate it while paused. `.help` lists console commands.
Press Enter on structured variables in viewers to expand them. Use `:q` to close
a floating viewer, `Ctrl-w w` to move between splits, and NvChad's `Ctrl-x` to
leave terminal input mode. Toggle breakpoints off with `Space d b` when finished;
breakpoints last for the current Neovim session.

The default configuration launches a standalone script and steps through your own
code (`justMyCode = true`). For modules, command-line arguments, or framework
entry points, add a configuration in `lua/configs/dap/python.lua` using `module`, `args`,
or `env` as described in the [debugpy configuration reference](https://github.com/microsoft/debugpy/wiki/Debug-configuration-settings).
See [nvim-dap's documentation](https://codeberg.org/mfussenegger/nvim-dap) and
`:help dap` for more workflows.

nvim-dap also reads `.vscode/launch.json` from Neovim's working directory and
offers those configurations when starting a session. Both `"type": "debugpy"`
and the older `"type": "python"` use Mason's debugpy adapter. Choose
`Python: current file` to use the default setup above, or select your project's
configuration to use its arguments, environment, and entry point.

If the debugger cannot start, check `:Mason` for `debugpy` and run
`:MasonInstall debugpy` if missing. Use `:DapShowLog` for adapter errors.
If imports fail, check that Neovim's working directory (`:pwd`) and the chosen
project environment match your project.

### Exceptions and session status

When the program raises an uncaught exception, the debugger pauses on that line and
opens a floating report with the exception type and message first, then your own
code's stack frames. The float does not take the cursor; focus it with `Space d e`
and close it with `q`. It also closes when execution continues. The report is kept
after `Space d t` or after the program ends, so `Space d e` reopens it. If a program
exits with a non-zero code without pausing, `Space d e` opens its terminal output
instead.

Python (`debugpy`) pauses on uncaught exceptions by default; JavaScript
(`pwa-node`, `pwa-chrome`) is configured to do the same. `Space d E` also pauses
on exceptions that are raised and then caught, like ticking both exception boxes in
VS Code (debugpy `raised`, js-debug `all`). Press it again to go back to uncaught only.
Both settings apply to running sessions and later ones.

The status line shows the debugger state between the file and diagnostics sections:
`running`, `paused`, `exception`, or `ended (exit N)`. With several sessions it shows
counts such as `2 sessions: 1 running, 1 paused`. `Space d S` lists every session of
this Neovim run, ended ones included (NvChad keeps `Space d s`), and selecting a live one
focuses it. State comes from nvim-dap listeners in `lua/configs/dap/debug.lua`; the
status-line module is registered in `lua/chadrc.lua`.

Run `nvim --headless -u NONE -l tests/dap_exceptions.lua` from this directory to check
this against real `debugpy` and `js-debug-adapter` on crashing programs.

## JavaScript and TypeScript

Install Node.js and npm before running `:MasonInstallAll`. Mason installs
`typescript-language-server` (enabled as `ts_ls`), `eslint-lsp` (enabled as
`eslint`), `prettier`, and `js-debug-adapter`. Run `:TSInstallAll` for the
JavaScript, TypeScript, and TSX syntax parsers, then restart Neovim.

`ts_ls` provides completion, type diagnostics, definitions (`gd`), references
(`grr`), and rename (`Space r a`) for JS, TS, JSX, and TSX. Open Neovim from the
project root so language servers and debug configurations use the right working
directory. Use the project's `tsconfig.json` or `jsconfig.json` to define which
files belong to the project. The installed `typescript-language-server` currently
requires TypeScript below version 7; projects using the native TypeScript 7
server need a different LSP configuration.

### Linting and formatting

ESLint supplies diagnostics and code actions; Conform runs Prettier on save.
The built-in `gra` LSP shortcut shows code actions, and
`:LspEslintFixAll` applies available ESLint fixes to the buffer.
ESLint formatting is disabled so Prettier handles formatting consistently.

For an existing project, install its declared dependencies with its package
manager and keep its ESLint and Prettier configuration. Mason installs editor
tools; the project's ESLint library, rules, and plugins remain project dependencies.
For a new npm project, install:

```sh
npm install -D eslint @eslint/js typescript typescript-eslint prettier eslint-config-prettier
```

Create `eslint.config.mjs` in that project (not in this Neovim config):

```js
import js from "@eslint/js";
import tseslint from "typescript-eslint";
import prettier from "eslint-config-prettier";

export default [js.configs.recommended, ...tseslint.configs.recommended, prettier];
```

Add environment globals and framework plugins to suit the project.
`eslint-config-prettier` disables lint rules that conflict with formatting.
Conform prefers a project's local Prettier installation and otherwise uses
Mason's executable. Both follow the project's Prettier configuration.

Use `:checkhealth vim.lsp` to inspect attached language servers and
`:ConformInfo` to inspect the selected formatter. ESLint only attaches in
projects with an ESLint configuration; `eslint_d` is not needed.

### Debugging

The same `Space d …` shortcuts documented above work for JS, TS, JSX, and TSX.
Set a breakpoint with `Space d b`, then use `Space d c` to choose:

- **Node: current file (compile TypeScript first)** launches a standalone Node
  script. For TypeScript, compile first with source maps enabled, for example
  `npx tsc --sourceMap --outDir dist`. The debugger uses the generated JavaScript
  and maps breakpoints back to the TypeScript source. JSX/TSX also needs a build;
  browser components should be debugged with the Chrome option.
- **Node: attach to process** selects an existing Node process. Start the app
  with `node --inspect-brk …` when you need it to pause before running your code.
- **Chrome: launch web app** prompts for the dev server URL (default:
  `http://localhost:5173`). Start the project's dev server first and install
  Chrome separately. Source maps from the build/dev server connect TS/TSX/JSX
  breakpoints to the code running in the browser.

For framework entry points, custom TypeScript runtimes, arguments, or environment
variables, use a project `.vscode/launch.json`. nvim-dap reads it automatically
from the working directory. Adapter types `pwa-node` and `pwa-chrome`, plus the
aliases `node` and `chrome`, are configured. Adapter ports are allocated per
session. See the [JavaScript debugger options](https://github.com/microsoft/vscode-js-debug/blob/main/OPTIONS.md)
for project-specific launch settings. Use `:DapShowLog` if a session cannot start.

## C and C++

Install the build tools with Homebrew, then run `:MasonInstallAll` and
`:TSInstallAll` (Mason adds `clangd`, `clang-format`, `codelldb` and
`neocmakelsp`; the parsers are `c`, `cpp` and `cmake`):

```sh
brew install cmake boost nlohmann-json cppcheck lcov
```

This setup is written for CMake projects such as frmcs-dmi (C++17, Boost.Test
and CTest on Apple clang). Open Neovim from the project, or open any file in it.
`clangd` and `neocmake` start automatically, and NvChad's LSP keys (`gd`, `gD`,
`gra`, `grr`) work as for other languages. `clangd` runs with
`--background-index`, `--fallback-style=none` and `--query-driver` for Apple's
compilers. It reads `build/compile_commands.json`, so no symlink in the project
is needed; run `Space c c` once and clangd restarts with the project's flags.

### Build and test

The project root is the top-most `CMakeLists.txt` that calls `project(` between
the current file and the git root. The shortcuts work from any file in the
project; outside a CMake project they only say so.

| Keys | Action |
| --- | --- |
| `Space c c` | Configure `build/` as Debug with `CMAKE_EXPORT_COMPILE_COMMANDS=ON` |
| `Space c b` | Build in the background (configures first if needed); compiler errors go to quickfix |
| `Space c t` | Build, then run `ctest --output-on-failure`; shows "N of M tests passed" and puts compiler, Boost.Test and `assert` failures in quickfix, with the full output in a split |
| `Space c T` | Build and run the test named after this file: its name without extension, or with `_test` added |
| `Space c r` | Pick a program in `build/`, type its arguments, run it in a terminal split from the project root |
| `Space c o` | Switch between header and source |

`Space c h` and `Space c m` keep their NvChad meaning. The code is in
`lua/configs/cmake.lua`; no plugin is involved. Arguments for `Space c r` and for
debugging are split on spaces, without shell quoting.

### Formatting

C and C++ are formatted on save, and by `Space f m`, only when a `.clang-format`
(or `_clang-format`) exists in the file's folder or above it. Without one, nothing
is formatted: `clang-format`'s fallback style would rewrite most of a project that
never used it, and the LSP fallback is turned off for C and C++ for the same
reason. CMake files are never formatted either: `neocmakelsp` would offer its own
style. `Space f m` tells you when it skips a file.

### Debugging

`Space d c` offers three C and C++ configurations, all using Mason's `codelldb`
(also available as `lldb`) with the program in the integrated terminal:

- **C++: debug a CTest test** builds, then debugs this file's test (otherwise asks which).
- **C++: debug a program in build/** builds, asks for the program and its arguments.
- **C++: attach to process**.

A failed build stops the launch and leaves the errors in quickfix. The shortcuts
documented under [Python debugging](#python-debugging) apply. A failed `assert`,
an uncaught exception or a crash pauses as an exception: the report (`Space d e`)
shows the program's `Assertion failed` or uncaught exception type and message,
lists only frames inside the project, and puts the cursor on the first of them.
`Space d E` additionally pauses at every `throw`, caught or not; by default only
uncaught failures stop. Debug builds come from `Space c c`: a plain configure has
no `-g` and shows no source.

### First session on frmcs-dmi

1. `cd path/to/frmcs-dmi && nvim modules/gateway_core/src/transport.cpp`.
2. `Space c c`: configures `build/` and restarts `clangd`, which then reads `build/compile_commands.json`.
3. `Space c t`: builds and runs the five CTest tests. Open the quickfix list with `:copen` if a failure was reported.
4. `Space d b` on a line, then `Space d c` and **C++: debug a CTest test**.

### If something does not work

- `:LspInfo` (or `:checkhealth vim.lsp`) shows whether `clangd` is attached and with which flags. Without `build/compile_commands.json` it has no include paths; run `Space c c`.
- After changing `CMakeLists.txt` or adding source files, run `Space c c` again so `clangd` sees them.
- `:DapShowLog` shows adapter errors; `:MasonInstallAll` installs `codelldb` if it is missing.
- A debug session without source lines usually means the project was configured without `-g`; run `Space c c`, which uses Debug.
- `:ConformInfo` shows why a file was or was not formatted.

## Adding a debugging language

1. Add a module under `lua/configs/dap/` that registers its adapters and configurations.
2. Require the module explicitly from `lua/configs/dap.lua`.
3. Add its filetypes to the triggers in `lua/plugins/dap.lua`.
4. Add its debugger package to `lua/configs/mason.lua` when needed.

## Image, Markdown, and HTML preview

Apple Terminal cannot draw images (it supports neither Sixel, Kitty graphics nor
iTerm2 inline images), so previews open in a separate window and nothing is drawn
inside the buffer.

| Shortcut | Action |
| --- | --- |
| `<leader>ip` or `:ImagePreview` | Open an image in macOS Preview |
| `<leader>mp` | Toggle the Markdown preview in your default browser (Markdown buffers) |
| `<leader>oh` | Open the current HTML file in your default browser |

`Space i p` opens, in this order of precedence, the nvim-tree entry under the cursor,
a Markdown image or link under the cursor, or the current buffer when it is an
image. Relative Markdown links resolve against the document's folder, not Neovim's
working directory; `http(s)` links open in the default browser. Missing files and
formats Preview cannot open (such as `.txt` or `.svg`) show a message and launch
nothing. `lua/configs/image_preview.lua` runs `open -a Preview <file>` with an
argument list, so names with spaces or shell characters are safe.

The Markdown preview uses [markdown-preview.nvim](https://github.com/iamcco/markdown-preview.nvim),
which serves the rendered page locally and refreshes it as you edit; relative
images work, including names with spaces. Its build step is `cd app && npm install`,
so Node.js and npm must be installed (`:Lazy restore` runs it). `render-markdown.nvim`
still renders Markdown inside the buffer. Run `:MarkdownPreviewStop` to stop the
server if the browser tab was closed by hand.

`Space o h` opens the saved HTML file. Use `:w` before opening it to include your
latest edits.

Headless tests (run from the repository root):

```sh
nvim --headless -u NONE -l tests/image_preview.lua
MKDP_DIR=~/.local/share/nvim/lazy/markdown-preview.nvim nvim --headless -u NONE -l tests/markdown_preview_server.lua
```

## Save changes

```sh
cd ~/.config/nvim
git status
git add .
git commit -m "Describe the config change"
git push
```

On another configured computer, run `git pull --ff-only` from `~/.config/nvim`
when local changes have been committed, then run `:Lazy restore`,
`:MasonInstallAll`, and `:TSInstallAll` inside Neovim. Restart Neovim after
restoring plugins so their restored versions are loaded.

## Sync changes from NvChad starter

With local changes committed, create a review branch from your fork's current
`main` and merge starter changes into it:

```sh
cd ~/.config/nvim
git switch main
git pull --ff-only origin main
git fetch upstream
git switch -c sync/nvchad-starter-YYYY-MM-DD
git merge upstream/main
git push -u origin HEAD
```

Replace `YYYY-MM-DD` with the date of the sync. If Git reports conflicts, resolve
them and commit the merge before pushing. Open a pull request in
`pholpaphankorn/nvchad-starter` with `main` as the base branch, review it, and merge
it when ready. Then switch back to `main` and run `git pull --ff-only origin main`.

The `upstream` remote points to the starter configuration. Updates to NvChad's
core and other plugins are managed separately through `:Lazy update`; commit
the resulting `lazy-lock.json` changes after checking the update.

## Credits

- [NvChad](https://github.com/NvChad/NvChad) and its [starter](https://github.com/NvChad/starter).
- [LazyVim starter](https://github.com/LazyVim/starter), which inspired NvChad's starter.
