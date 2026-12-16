{
  pkgs,
  packages,
  home-manager,
  module,
}:
let
  inherit (packages)
    api
    cli
    mcp
    skills
    ;
  workspaces = [
    "--workspace=api"
    "--workspace=cli"
    "--workspace=mcp"
  ];
  home =
    settings:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        module
        {
          home = {
            username = "revx-test";
            homeDirectory = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/revx-test" else "/home/revx-test";
            stateVersion = "26.11";
          };
          manual.manpages.enable = false;
          programs.revolut-x = settings;
        }
      ];
    }).activationPackage;
  standard = home { enable = true; };
  custom = home {
    enable = true;
    cli.enable = false;
    mcp.enable = false;
    mcp.register = true;
    skills = [
      "revx-account"
      "revx-market"
    ];
    skillDirectories = [
      ".agents/skills"
      ".claude/skills"
    ];
  };
in
{
  upstream = cli.overrideAttrs (_: {
    pname = "revolut-x-upstream-tests";
    npmInstallFlags = workspaces;
    npmBuildFlags = workspaces;
    doCheck = true;
    checkPhase = ''
      export HOME="$TMPDIR/home" CI=true
      mkdir -p "$HOME"
      npm test --workspace=api --workspace=cli --workspace=mcp -- --maxWorkers=3 --minWorkers=1
    '';
    installPhase = "touch $out";
  });

  runtime =
    pkgs.runCommand "revolut-x-runtime"
      {
        nativeBuildInputs = [
          cli
          mcp
          pkgs.nodejs_22
          pkgs.jq
        ];
      }
      ''
        export HOME="$TMPDIR"
        test "$(revx --version)" = "${cli.version}"
        revx --help > /dev/null

        mkdir -p node_modules/@revolut
        ln -s ${api}/lib/node_modules/@revolut/revolut-x-api node_modules/@revolut/
        test -s node_modules/@revolut/revolut-x-api/dist/index.d.ts
        node --input-type=module -e '
          import { RevolutXClient } from "@revolut/revolut-x-api";
          if (typeof RevolutXClient !== "function") process.exit(1);
        '

        revolut-x-mcp > replies.jsonl <<'EOF'
        {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"nix-check","version":"1"}}}
        {"jsonrpc":"2.0","method":"notifications/initialized"}
        {"jsonrpc":"2.0","id":2,"method":"tools/list"}
        EOF
        jq -se '
          any(.[]; .id == 1 and .result.serverInfo.name == "Revolut X") and
          any(.[]; .id == 2 and any(.result.tools[]; .name == "get_tickers"))
        ' replies.jsonl
        diff -r ${../skills} ${skills}/share/revolut-x/skills
        touch "$out"
      '';

  home-manager = pkgs.runCommand "revolut-x-home-manager" { } ''
    test -x ${standard}/home-path/bin/revx
    test -x ${standard}/home-path/bin/revolut-x-mcp
    test ! -e ${standard}/home-files/.config/mcp/mcp.json
    for skill in ${../skills}/*; do
      cmp "$skill/SKILL.md" "${standard}/home-files/.agents/skills/$(basename "$skill")/SKILL.md"
    done

    test ! -e ${custom}/home-path/bin/revx
    test ! -e ${custom}/home-path/bin/revolut-x-mcp
    for dir in .agents .claude; do
      test -s "${custom}/home-files/$dir/skills/revx-market/SKILL.md"
      test -s "${custom}/home-files/$dir/skills/revx-account/SKILL.md"
      test ! -e "${custom}/home-files/$dir/skills/revx-trading"
    done
    ${pkgs.lib.getExe pkgs.jq} -e '.mcpServers["revolut-x"].command == "${pkgs.lib.getExe mcp}"' \
      ${custom}/home-files/.config/mcp/mcp.json
    touch "$out"
  '';
}
