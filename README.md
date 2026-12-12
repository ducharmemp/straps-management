# straps-management

Straps users get one Neovim notification when GitHub has newer commits for installed Straps plugins. Use your plugin manager to review and install updates.

**Each check sends repository names and installed commit hashes to GitHub.** The plugin uses curl without credentials. GitHub rate limits apply. Install Neovim 0.11 or newer and curl. Git checkout discovery also requires Git.

## lazy.nvim

```lua
{ 'ducharmemp/straps-management', lazy = false, main = 'straps_management', opts = {} }
```

Open `:Lazy` to review plugins. `:Lazy update` updates plugins across your configuration.

## vim.pack (Neovim 0.12+)

```lua
vim.pack.add({ 'https://github.com/ducharmemp/straps-management' })
require('straps_management').setup()
```

Run `:lua vim.pack.update()` to review updates.

## Nixvim

If your straps-suite version includes management, configure `plugins.straps-suite.settings.extensions.management` there. The suite defaults to manual checks. Use the following standalone setup only when the suite does not supply management.

Add `inputs.straps-management = { url = "github:ducharmemp/straps-management"; flake = false; };` to your flake. In a Nixvim module with `inputs` and `pkgs` in scope, add:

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
        ['straps-suite'] = '${inputs.straps-suite.rev}',
        ['straps-management'] = '${inputs.straps-management.rev}',
      },
    })
  '';
}
```

The suite pins its dependencies. Track the suite input as a unit. For standalone inputs, replace the suite entry with entries such as `straps = '${inputs.straps.rev}'`. Run `nix flake update straps-suite` for a suite update, then rebuild.

## Check the installation

Run `:StrapsUpdates`. Expect a list of updates, confirmation that plugins are current, or details about skipped plugins and failures. See `:help straps-management` for options.

Interactive sessions check 1.5 seconds after setup and revisit the schedule each hour or each interval, whichever comes first. The default interval between attempts is 86400 seconds. Set `auto_check = false` for manual checks or `interval` to a positive integer in seconds. Automatic checks suppress errors. The plugin stores the last attempt time in `stdpath('state')/straps-management/last-check`.

Discovery reads active vim.pack specs and installed lazy.nvim specs for known `ducharmemp` repositories on GitHub. It skips explicit branch and version selections, pins and local lazy.nvim overrides. The plugin compares checkout HEAD against GitHub's default branch. It reports updates when the upstream history extends the installed commit.

For other managers, pass `revisions = { straps = installed_commit }` and `hint = 'Run your manager’s update command.'` to setup. Supply full 40-digit hexadecimal commits for official repositories that follow the default branch. The plugin trusts explicit entries. It skips conflicting revisions for the same repository.

## Tests

Run `nvim --headless -u NONE -l tests/run.lua` from the plugin directory. Expect the assertion and counterfactual checks to pass without network access.
