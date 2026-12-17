{
  lib,
  buildNpmPackage,
  fetchNpmDeps,
  makeWrapper,
  nodejs_22,
  stdenvNoCC,
  ...
}:

let
  nodejs = nodejs_22;
  version = (lib.importJSON ../api/package.json).version;
  meta = {
    license = lib.licenses.mit;
    homepage = "https://github.com/revolut-engineering/revolut-x-api";
  };
  source =
    paths:
    lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions paths;
    };
  npmDeps = fetchNpmDeps {
    name = "revolut-x-npm-deps";
    src = source [ ../package-lock.json ];
    hash = "sha256-D3D1ifS8Zz4cTPhy3NeGI4tryZbPnLuPy+PP8H6sdR4=";
  };
  workspace =
    name: attrs:
    let
      flags = [ "--workspace=api" ] ++ lib.optional (name != "api") "--workspace=${name}";
    in
    buildNpmPackage {
      inherit version nodejs npmDeps;
      pname = "revolut-x-${name}";
      src = source [
        ../package.json
        ../package-lock.json
        ../api
        ../cli
        ../mcp
        ../integration-tests/package.json
        ../LICENSE
      ];
      nativeBuildInputs = [ makeWrapper ];
      npmInstallFlags = flags;
      npmRebuildFlags = [ "--ignore-scripts" ];
      npmBuildFlags = flags;
      installPhase = ''
        runHook preInstall
        ${attrs.install}
        runHook postInstall
      '';
      meta = meta // attrs.meta;
    };
in
rec {
  default = cli;

  api = workspace "api" {
    meta.description = "Typed Node.js client for the Revolut X API";
    install = ''
      pkg="$out/lib/node_modules/@revolut/revolut-x-api"
      mkdir -p "$pkg/node_modules"
      cp -R api/{dist,package.json,LICENSE} "$pkg/"
      cp -R node_modules/zod "$pkg/node_modules/"
    '';
  };

  cli = workspace "cli" {
    meta = {
      description = "Revolut X command-line interface";
      mainProgram = "revx";
    };
    install = ''
      npm ci --omit=dev --ignore-scripts $npmInstallFlags
      pkg="$out/lib/revolut-x-cli"
      mkdir -p "$pkg"
      cp -R node_modules "$pkg/"
      for workspace in api cli; do
        mkdir -p "$pkg/$workspace"
        cp -R "$workspace"/{dist,package.json,LICENSE} "$pkg/$workspace/"
        if [ -d "$workspace/node_modules" ]; then
          cp -R "$workspace/node_modules" "$pkg/$workspace/"
        fi
      done
      makeWrapper ${nodejs}/bin/node "$out/bin/revx" \
        --add-flags "$out/lib/revolut-x-cli/cli/dist/bin/revx.js"
    '';
  };

  mcp = workspace "mcp" {
    meta = {
      description = "Revolut X MCP server over standard input and output";
      mainProgram = "revolut-x-mcp";
    };
    install = ''
      install -Dm644 mcp/dist/index.js "$out/lib/revolut-x-mcp/index.mjs"
      install -Dm644 LICENSE "$out/share/licenses/revolut-x-mcp/LICENSE"
      makeWrapper ${nodejs}/bin/node "$out/bin/revolut-x-mcp" \
        --add-flags "$out/lib/revolut-x-mcp/index.mjs"
    '';
  };

  skills = stdenvNoCC.mkDerivation {
    pname = "revolut-x-skills";
    inherit version;
    src = source [
      ../skills
      ../LICENSE
    ];
    dontBuild = true;
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/share/revolut-x"
      cp -R skills "$out/share/revolut-x/"
      install -Dm644 LICENSE "$out/share/licenses/revolut-x-skills/LICENSE"
      runHook postInstall
    '';
    meta = meta // {
      description = "Revolut X agent skills for revx";
    };
  };
}
