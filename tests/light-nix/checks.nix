{
  pkgs,
  self,
  binaryInfo,
  source,
}:
let
  lib = pkgs.lib;
  system = pkgs.stdenv.hostPlatform.system;

  binaryRecorded = binaryInfo.system == system;
  mismatchedSystem = if system == "aarch64-linux" then "x86_64-linux" else "aarch64-linux";

  buildTools = [
    pkgs.bash
    pkgs.coreutils
    pkgs.diffutils
    pkgs.gnugrep
    pkgs.gnused
    pkgs.jq
  ];

  test =
    name: script:
    pkgs.runCommand "light-nix-${name}" {
      nativeBuildInputs = buildTools;
    } script;

  pass =
    name:
    test name ''
      touch $out
    '';

  fallback = pkgs.callPackage ../../nix/binary.nix {
    name = "ojuny-cli";
    file = "fixture";
    fetchurl = _: ./fixtures/asset.sh;
    info = {
      repo = "probe/repo";
      inherit system;
      tag = "v0.2.0";
      version = "0.2.0";
      url = "file://fixture";
      hash = "";
    };
  };

  mismatched = pkgs.callPackage ../../nix/binary.nix {
    name = "ojuny-cli";
    file = "fixture";
    fetchurl = _: ./fixtures/asset.sh;
    info = {
      repo = "probe/repo";
      system = mismatchedSystem;
      tag = "v1";
      version = "1";
      url = "file://fixture";
      hash = "";
    };
  };
in
{
  # INVENTORY: flake.1.1
  light-nix-flake-1-1 =
    assert
      builtins.attrNames self.packages == [
        "aarch64-linux"
        "x86_64-linux"
      ];
    assert
      builtins.attrNames self.checks == [
        "aarch64-linux"
        "x86_64-linux"
      ];
    pass "flake-1-1";

  # INVENTORY: flake.1.2
  light-nix-flake-1-2 =
    assert lib.all
      (
        targetSystem:
        lib.all (name: builtins.hasAttr name self.packages.${targetSystem}) [
          "default"
          "ojuny-cli"
          "ojuny-patches-cli"
        ]
      )
      [
        "aarch64-linux"
        "x86_64-linux"
      ];
    assert lib.all
      (
        targetSystem:
        lib.all (name: builtins.hasAttr name self.checks.${targetSystem}) [
          "binary-programs"
          "cli-reference-current"
          "default"
          "lint"
          "ojuny-cli"
          "ojuny-patches-cli"
          "tests"
        ]
      )
      [
        "aarch64-linux"
        "x86_64-linux"
      ];
    assert lib.all
      (
        targetSystem:
        lib.all (name: builtins.hasAttr name self.apps.${targetSystem}) [
          "ci"
          "default"
          "ojuny"
          "ojuny-patches"
        ]
      )
      [
        "aarch64-linux"
        "x86_64-linux"
      ];
    assert lib.all (targetSystem: builtins.hasAttr "default" self.devShells.${targetSystem}) [
      "aarch64-linux"
      "x86_64-linux"
    ];
    assert lib.all (targetSystem: self.formatter.${targetSystem} != null) [
      "aarch64-linux"
      "x86_64-linux"
    ];
    pass "flake-1-2";

  # INVENTORY: flake.1.3
  light-nix-flake-1-3 =
    assert !(builtins.hasAttr "aarch64-darwin" self.packages);
    assert !(builtins.hasAttr "aarch64-darwin" self.checks);
    pass "flake-1-3";

  # INVENTORY: flake.3.1
  light-nix-flake-3-1 =
    if binaryRecorded then
      assert
        (self.lib.mkBinary {
          inherit system;
          package = "ojuny-cli";
        }).drvPath == (self.lib.mkBinary {
          inherit system;
          package = "ojuny-cli";
          tag = binaryInfo.latest;
        }).drvPath;
      pass "flake-3-1"
    else
      assert
        !(builtins.tryEval (
          (self.lib.mkBinary {
            inherit system;
            package = "ojuny-cli";
          }).drvPath
        )).success;
      pass "flake-3-1";

  # INVENTORY: flake.3.2
  light-nix-flake-3-2 =
    if binaryRecorded then
      assert
        (self.lib.mkBinary {
          inherit system;
          package = "ojuny-cli";
          tag = "v0.1.0-hotfix-1";
        }).drvPath != (self.lib.mkBinary {
          inherit system;
          package = "ojuny-cli";
        }).drvPath;
      assert
        (self.lib.mkBinary {
          inherit system;
          package = "ojuny-cli";
          tag = "v0.1.0-hotfix-1";
        }).version == binaryInfo.releases."v0.1.0-hotfix-1".version;
      pass "flake-3-2"
    else
      assert
        !(builtins.tryEval (
          (self.lib.mkBinary {
            inherit system;
            package = "ojuny-cli";
            tag = "v0.1.0-hotfix-1";
          }).drvPath
        )).success;
      pass "flake-3-2";

  # INVENTORY: flake.3.3
  light-nix-flake-3-3 =
    assert
      !(builtins.tryEval (
        (self.lib.mkBinary {
          inherit system;
          package = "ojuny-cli";
          tag = "v9.9.9";
        }).drvPath
      )).success;
    test "flake-3-3" ''
      grep -qE "release '.+' is not recorded in binary-url.json" ${source}/flake.nix
      touch $out
    '';

  # INVENTORY: flake.3.4
  light-nix-flake-3-4 =
    assert
      !(builtins.tryEval (
        (self.lib.mkBinary {
          inherit system;
          package = "other";
        }).drvPath
      )).success;
    test "flake-3-4" ''
      grep -qE "package '.+' is not recorded in release '.+'" ${source}/flake.nix
      touch $out
    '';

  # INVENTORY: flake.6.1
  light-nix-flake-6-1 =
    assert self.packages.${system}.default.drvPath == self.packages.${system}.ojuny-cli.drvPath;
    pass "flake-6-1";

  # INVENTORY: flake.7.1
  light-nix-flake-7-1 =
    assert
      binaryInfo.system == system
      -> lib.all (name: builtins.hasAttr name self.packages.${system}) [
        "ojuny-cli-binary"
        "ojuny-patches-binary"
      ];
    pass "flake-7-1";

  # INVENTORY: flake.7.2
  light-nix-flake-7-2 =
    assert !(builtins.hasAttr "ojuny-cli-binary" self.packages.aarch64-linux);
    assert !(builtins.hasAttr "ojuny-patches-binary" self.packages.aarch64-linux);
    pass "flake-7-2";

  # INVENTORY: flake.8.1
  light-nix-flake-8-1 = test "flake-8-1" ''
    grep -qF 'binaryInfo == null' ${source}/flake.nix
    grep -qF 'ojuny-cli: binary-url.json is missing' ${source}/flake.nix
    touch $out
  '';

  # INVENTORY: flake.8.2
  light-nix-flake-8-2 =
    assert
      !(builtins.tryEval (
        (self.lib.mkBinary {
          inherit system;
          package = "ojuny-cli";
          tag = "v9.9.9";
        }).drvPath
      )).success;
    test "flake-8-2" ''
      grep -qE "release '.+' is not recorded in binary-url.json" ${source}/flake.nix
      touch $out
    '';

  # INVENTORY: flake.8.3
  light-nix-flake-8-3 =
    assert fallback.meta.mainProgram == "ojuny-cli";
    test "flake-8-3" ''
      test -x ${fallback}/bin/ojuny-cli
      grep -qF 'packageInfo.program or package' ${source}/flake.nix
      touch $out
    '';

  # INVENTORY: flake.9.1
  light-nix-flake-9-1 =
    assert self.apps.${system}.ojuny.type == "app";
    assert self.apps.${system}.ojuny.program == "${self.packages.${system}.ojuny-cli}/bin/ojuny";
    pass "flake-9-1";

  # INVENTORY: flake.10.1
  light-nix-flake-10-1 =
    assert
      self.apps.${system}.ojuny-patches.program
      == "${self.packages.${system}.ojuny-patches-cli}/bin/ojuny-patches";
    pass "flake-10-1";

  # INVENTORY: flake.11.1
  light-nix-flake-11-1 =
    assert self.apps.${system}.default.program == self.apps.${system}.ojuny.program;
    pass "flake-11-1";

  # INVENTORY: flake.12.2
  light-nix-flake-12-2 = test "flake-12-2" ''
    wrapper=${self.apps.${system}.ci.program}
    test -x "$wrapper"
    grep -q 'export PATH' "$wrapper"
    grep -q -- '-nix-' "$wrapper"
    touch $out
  '';

  # INVENTORY: flake.19.1
  light-nix-flake-19-1 =
    assert self.checks.${system}.default.drvPath == self.checks.${system}.ojuny-cli.drvPath;
    pass "flake-19-1";

  # INVENTORY: flake.20.1
  light-nix-flake-20-1 =
    let
      names = map (
        package: lib.toLower (package.pname or package.name)
      ) self.devShells.${system}.default.nativeBuildInputs;
    in
    assert lib.all (tool: lib.any (name: lib.hasPrefix tool name) names) [
      "bash"
      "gawk"
      "git"
      "jq"
      "nixfmt"
      "scdoc"
      "shellcheck"
      "shfmt"
    ];
    pass "flake-20-1";

  # INVENTORY: flake.21.1
  light-nix-flake-21-1 =
    assert self.formatter.${system}.pname == "nixfmt";
    test "flake-21-1" ''
      work=$(mktemp -d)
      printf '{\n  a=1;\n}\n' > "$work/input.nix"
      ${self.formatter.${system}}/bin/nixfmt "$work/input.nix"
      grep -q 'a = 1;' "$work/input.nix"
      touch $out
    '';

  # INVENTORY: build.1.1
  light-nix-build-1-1 =
    assert self.packages.${system}.ojuny-cli.version == "0.1.0";
    assert self.packages.${system}.ojuny-patches-cli.version == "0.1.0";
    pass "build-1-1";

  # INVENTORY: build.1.2
  light-nix-build-1-2 =
    let
      package = self.packages.${system}.ojuny-cli;
    in
    assert package.pname == "ojuny-cli";
    assert package.version == "0.1.0";
    assert package ? src;
    assert package ? postInstall;
    pass "build-1-2";

  # INVENTORY: build.1.3
  light-nix-build-1-3 =
    assert
      builtins.attrNames (builtins.functionArgs (import ../../lib/mk-cli.nix)) == [
        "bash"
        "lib"
        "scdoc"
        "stdenvNoCC"
      ];
    assert lib.all (hasDefault: hasDefault == false) (
      builtins.attrValues (builtins.functionArgs (import ../../lib/mk-cli.nix))
    );
    pass "build-1-3";

  # INVENTORY: build.6.1
  light-nix-build-6-1 =
    let
      phase = self.packages.${system}.ojuny-cli.drvAttrs.installPhase;
    in
    assert lib.hasInfix ''OJUNY_LIB_DIR="$out/share/ojuny-cli/lib"'' phase;
    assert lib.hasInfix ''OJUNY_VERSION="0.1.0"'' phase;
    pass "build-6-1";

  # INVENTORY: build.8.1
  light-nix-build-8-1 =
    assert self.packages.${system}.ojuny-cli.meta.mainProgram == "ojuny";
    pass "build-8-1";

  # INVENTORY: build.8.2
  light-nix-build-8-2 =
    assert self.packages.${system}.ojuny-cli.meta.license.shortName == "gpl3Plus";
    assert self.packages.${system}.ojuny-cli.meta.platforms == lib.platforms.linux;
    pass "build-8-2";

  # INVENTORY: build.8.3
  light-nix-build-8-3 =
    assert
      self.packages.${system}.ojuny-cli.meta.description
      == "Main entry point for the ojuny command line utilities";
    pass "build-8-3";

  # INVENTORY: build.13.2
  light-nix-build-13-2 =
    assert !(builtins.tryEval mismatched.drvPath).success;
    test "build-13-2" ''
      grep -qF 'binary-url.json records a ''${info.system} binary, not ''${system}' ${source}/nix/binary.nix
      grep -qF '"''${name}:' ${source}/nix/binary.nix
      touch $out
    '';
}
