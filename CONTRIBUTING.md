# Contributing to straps-management

## Run the tests

1. From the repository root, run `nvim --headless -u NONE -l tests/run.lua`.
2. Check that the assertion and counterfactual checks pass. The tests need no network access.

`nix flake check path:. --no-write-lock-file` runs the same file in a Nix build. `.github/workflows/ci.yml` runs `nix flake check` on each push and pull request.

## Documentation

Behavior changes go in `doc/straps-management.txt` in the same change. Change `README.md` only when the change alters the pitch, the requirements, the install steps, the quick start, the headline features or a data disclosure; the README holds no full option reference, limits or edge cases.
