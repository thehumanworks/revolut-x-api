flake:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.revolut-x;
  packages = flake.packages.${pkgs.stdenv.hostPlatform.system};
  skillNames = builtins.attrNames (
    lib.filterAttrs (
      name: kind: kind == "directory" && builtins.pathExists (../skills + "/${name}/SKILL.md")
    ) (builtins.readDir ../skills)
  );
  skillDirectory = lib.types.addCheck (lib.types.pathWith { absolute = false; }) (
    path:
    lib.all (
      part:
      !builtins.elem part [
        ""
        "."
        ".."
      ]
    ) (lib.splitString "/" path)
  );
in
{
  options.programs.revolut-x = {
    enable = lib.mkEnableOption "Revolut X tools and skills";

    cli.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the revx command in the user profile.";
    };

    mcp.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the revolut-x-mcp command in the user profile.";
    };

    mcp.register = lib.mkEnableOption "Revolut X in Home Manager's shared MCP configuration";

    skills = lib.mkOption {
      type = lib.types.listOf (lib.types.enum skillNames);
      default = skillNames;
      example = [
        "revx-market"
        "revx-account"
      ];
      description = "Skills to link into each skill directory. An empty list disables skill links.";
    };

    skillDirectories = lib.mkOption {
      type = lib.types.listOf skillDirectory;
      default = [ ".agents/skills" ];
      example = [
        ".agents/skills"
        ".claude/skills"
      ];
      description = "Skill directories relative to the user's home directory.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages =
      lib.optional cfg.cli.enable packages.cli ++ lib.optional cfg.mcp.enable packages.mcp;

    home.file = builtins.listToAttrs (
      lib.concatMap (
        directory:
        map (
          skill:
          lib.nameValuePair "${directory}/${skill}" {
            source = "${packages.skills}/share/revolut-x/skills/${skill}";
          }
        ) cfg.skills
      ) cfg.skillDirectories
    );

    programs.mcp = lib.mkIf cfg.mcp.register {
      enable = true;
      servers.revolut-x.command = lib.getExe packages.mcp;
    };
  };
}
