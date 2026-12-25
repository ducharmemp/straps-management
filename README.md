# straps-management

Checks GitHub for newer commits of Straps and the extensions it knows about, and tells you which to update. An extension for [Straps](https://github.com/ducharmemp/straps).

```text
Straps updates available: straps, straps-suite
:Lazy
```

You get one Neovim notification when an update exists, with the command your plugin manager uses to install it. Nothing updates on its own: you review and install the update with your plugin manager. `:help straps-management-discovery` lists the repositories it checks; `:StrapsUpdates` names each installed Straps plugin it found and did not check.

**On each check, straps-management sends repository names and installed commit hashes to GitHub (`api.github.com`).** Standalone installs check automatically, at most once a day; straps-suite turns that off. curl sends no credentials, so the checks need no GitHub account and cost nothing. GitHub limits how many requests it answers from one IP address without an account. See `:help straps-management-data`.

## Requirements

Neovim 0.11 or newer, curl, and Git for lazy.nvim and vim.pack checkouts (the Git clones those managers keep). straps-management does not load Straps, so it runs without Straps installed.

## Install

Included in [straps-suite](https://github.com/ducharmemp/straps-suite) as `extensions.management`. straps-suite turns automatic checks off; run `:StrapsUpdates` to check.

## Quick start

Run `:StrapsUpdates`. Expect one of these results:

- A list of updates.
- "Straps plugins are up to date."
- "Straps update check incomplete." with the plugins it skipped or could not check and the failures (`:help straps-management-troubleshooting`).
- "No eligible Straps plugins found." when discovery finds no Straps plugin (`:help straps-management-discovery`).

Standalone installs also check on their own: 1.5 seconds after `setup()` and then hourly, each time only if a UI is attached and the last check is older than a day.

## Standalone install

Use these setups only when straps-suite does not supply management.

lazy.nvim:

```lua
{ 'ducharmemp/straps-management', lazy = false, main = 'straps_management', opts = {} }
```

vim.pack (requires Neovim 0.12):

```lua
vim.pack.add({ 'https://github.com/ducharmemp/straps-management' })
require('straps_management').setup()
```

Nixvim: the repository has no Nixvim module. Add `inputs.straps-management = { url = "github:ducharmemp/straps-management"; flake = false; };` to your flake. In a Nixvim module with `inputs` and `pkgs` in scope, add:

```nix
{
  extraPlugins = [ (pkgs.vimUtils.buildVimPlugin {
    pname = "straps-management";
    version = inputs.straps-management.shortRev;
    src = inputs.straps-management;
  }) ];
  extraPackages = [ pkgs.curl ];
  extraConfigLua = ''
    require('straps_management').setup({
      revisions = {
        straps = '${inputs.straps.rev}',
        ['straps-management'] = '${inputs.straps-management.rev}',
      },
    })
  '';
}
```

Nixvim installs have no checkout to read, so `:StrapsUpdates` lists their Straps plugins as not checked. `revisions` maps a repository name to its installed commit. The example covers Straps and straps-management; add one entry for each other Straps input you install. The `straps` line assumes a `straps` flake input; delete it if your flake has none.

## Configuration

- `auto_check = false` turns off automatic checks.
- `interval` sets the minimum seconds between automatic checks (default `86400`).
- `revisions` maps repository names to installed commits for managers that straps-management cannot read.

See `:help straps-management` for every option.

## Documentation

`:help straps-management` covers `:StrapsUpdates`, the options, the check schedule, which repositories it finds and troubleshooting.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for the test command.
