# Revolut X with Nix

Use the `nix` branch of [thehumanworks/revolut-x-api](https://github.com/thehumanworks/revolut-x-api/tree/nix).
The fork keeps `master` aligned with Revolut. The flake supports `aarch64-darwin`,
`aarch64-linux` and `x86_64-linux`. Enable `nix-command` and `flakes` in Nix.

## Run or install the tools

```sh
revxFlake=github:thehumanworks/revolut-x-api/nix
nix run "$revxFlake#cli" -- --help
nix profile add "$revxFlake#cli" "$revxFlake#mcp"
```

The commands include their Node.js runtime. You can select each package independently.

| Flake output | What you get |
| --- | --- |
| `#cli` or the default | `bin/revx` |
| `#mcp` | `bin/revolut-x-mcp`, a server using standard input and output |
| `#api` | The Node.js client and TypeScript declarations in `lib/node_modules/@revolut/revolut-x-api` |
| `#skills` | All seven skill directories in `share/revolut-x/skills` |

For a client that launches an MCP server, set its command to `revolut-x-mcp`.
If the client cannot see your shell's PATH, use the full path from
`command -v revolut-x-mcp`. You can also start it with `nix run "$revxFlake#mcp"`.
It waits for MCP messages on standard input.

Run `revx configure` separately when you want to connect your account. Keep credentials
and key files out of Nix expressions, the Nix store and Git.

## Add the flake to a configuration

Add this input in your existing `flake.nix` and include `revx` in the arguments to `outputs`.

```nix
inputs.revx.url = "github:thehumanworks/revolut-x-api/nix";
```

Your lock file pins the revision. Use `nix flake update revx` to take a newer revision.

### NixOS or nix-darwin

Add this module to the system's `modules` list inside `outputs` to make both commands
and the skill files available to all users.

```nix
({ pkgs, ... }:
  let
    tools = revx.packages.${pkgs.stdenv.hostPlatform.system};
  in {
    environment.systemPackages = [ tools.cli tools.mcp tools.skills ];
    environment.pathsToLink = [ "/share/revolut-x" ];
  })
```

The system exposes the skills under `/run/current-system/sw/share/revolut-x/skills`.
Agent discovery depends on each user's skill directories. Use Home Manager for those
links or point your agent at the shared directory.

### Home Manager

Add these entries to your Home Manager `modules` list inside `outputs`.

```nix
revx.homeManagerModules.default
{
  programs.revolut-x.enable = true;
}
```

This installs both commands and links each skill separately under `~/.agents/skills`.
It leaves other skills in place. Home Manager checks for existing files at the same
paths during activation. MCP registration is off by default.

For example, if the system already provides the commands, use the following settings
to link two skills for two clients and register the server.

```nix
programs.revolut-x = {
  enable = true;
  cli.enable = false;
  mcp.enable = false;
  mcp.register = true;
  skills = [ "revx-account" "revx-market" ];
  skillDirectories = [ ".agents/skills" ".claude/skills" ];
};
```

`mcp.register` enables Home Manager's shared `programs.mcp` configuration and registers
`revolut-x` with the absolute executable path in the Nix store. It works independently
of installing the command in the user profile. Agents must support that configuration.
Set `skills = [ ];` to skip skill links. Directory names are relative to the home directory.

## Import the API client

In an empty project directory with Node.js 20 or newer, link the package into the
project so Node can resolve the ES module by name.

```sh
nix build github:thehumanworks/revolut-x-api/nix#api
mkdir -p node_modules/@revolut
ln -s "$PWD/result/lib/node_modules/@revolut/revolut-x-api" node_modules/@revolut/
node --input-type=module -e '
  import { RevolutXClient } from "@revolut/revolut-x-api";
  console.log(RevolutXClient.name);
'
```

Keep the `result` link while using this example. In a Nix build, use the package's
store path in place of `$PWD/result`.

## Maintain the fork

From a checkout of the `nix` branch, run the checks and build the individual outputs.

```sh
nix flake check --no-update-lock-file
nix build --no-link .#cli .#mcp .#api .#skills
```

The checks run the API, CLI and MCP unit tests, start the packaged commands, import
the client, compare the skills and build two Home Manager generations. They require
no Revolut account and do not activate a profile.

After updating `package-lock.json`, calculate the new npm dependency hash and
replace `npmDeps.hash` in [packages.nix](packages.nix).

```sh
nix run github:NixOS/nixpkgs/nixos-26.11#prefetch-npm-deps -- package-lock.json
```

Review the API's runtime dependencies when updating. The API package currently
includes Zod. The CLI installs production dependencies from the workspace lock,
and the MCP package uses Revolut's bundled build.
