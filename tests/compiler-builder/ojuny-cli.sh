#!/usr/bin/env bash
set -euo pipefail

repo=${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() {
    printf 'FAIL %s: %s\n' "$1" "$2" >&2
    exit 1
}

copy_repo() {
    local destination=$1
    mkdir -p "$destination"
    cp -a "$repo/." "$destination/"
    rm -rf "$destination/.git"
    rm -rf "$destination"/result "$destination"/result-*
}

build_attr() {
    local source=$1 attribute=$2
    nix build "path:$source#$attribute" --no-link --print-out-paths --no-write-lock-file
}

build_expr() {
    local expression=$1
    nix build --impure --expr "$expression" --no-link --print-out-paths --no-write-lock-file
}

# INVENTORY: flake.3.5
test_flake_3_5() {
    local copy=$work/flake-3-5 hotfix latest expression pname
    copy_repo "$copy"
    jq 'del(.releases["v0.2.0"].packages["ojuny-cli"].program)' \
        "$copy/binary-url.json" >"$copy/binary-url.json.tmp"
    mv "$copy/binary-url.json.tmp" "$copy/binary-url.json"

    expression="let f = (builtins.getFlake \"path:$copy\").lib.mkBinary; in f { system = \"x86_64-linux\"; tag = \"v0.1.0-hotfix-1\"; package = \"ojuny-cli\"; }"
    hotfix=$(build_expr "$expression")
    pname=$(nix eval --impure --raw --expr "$expression" --apply 'd: d.pname')
    [ "$pname" = "ojuny-cli" ] || fail flake.3.5 "derivation pname is '$pname'"
    [ -x "$hotfix/bin/ojuny" ] || fail flake.3.5 "missing bin/ojuny for a release with a program"

    expression="let f = (builtins.getFlake \"path:$copy\").lib.mkBinary; in f { system = \"x86_64-linux\"; tag = \"v0.2.0\"; package = \"ojuny-cli\"; }"
    latest=$(build_expr "$expression")
    pname=$(nix eval --impure --raw --expr "$expression" --apply 'd: d.pname')
    [ "$pname" = "ojuny-cli" ] || fail flake.3.5 "derivation pname is '$pname'"
    [ -x "$latest/bin/ojuny-cli" ] || fail flake.3.5 "missing the package-name wrapper when no program is recorded"
}

# INVENTORY: flake.4.2
test_flake_4_2() {
    local out
    out=$(build_attr "$repo" packages.x86_64-linux.ojuny-cli)
    [ -f "$out/share/man/man1/ojuny.1.gz" ] || fail flake.4.2 "missing the man page"
    [ -f "$out/share/bash-completion/completions/ojuny" ] || fail flake.4.2 "missing the bash completion"
    [ -f "$out/share/zsh/site-functions/_ojuny" ] || fail flake.4.2 "missing the zsh completion"
    [ -f "$out/share/fish/vendor_completions.d/ojuny.fish" ] || fail flake.4.2 "missing the fish completion"
    printf '%s\n' "$out" >"$work/ojuny-cli.out"
}

# INVENTORY: flake.4.3
test_flake_4_3() {
    local out
    out=$(cat "$work/ojuny-cli.out")
    [ -f "$out/share/systemd/user/ojuny-ipc.service" ] || fail flake.4.3 "missing the IPC unit"
}

# INVENTORY: flake.4.4
test_flake_4_4() {
    local out
    out=$(cat "$work/ojuny-cli.out")
    [ -x "$out/bin/ojuny" ] || fail flake.4.4 "the package has no bin/ojuny"
    [ -x "$out/libexec/ojuny" ] || fail flake.4.4 "the package has no libexec/ojuny"
}

# INVENTORY: flake.5.2
test_flake_5_2() {
    local out
    out=$(build_attr "$repo" packages.x86_64-linux.ojuny-patches-cli)
    [ -f "$out/share/man/man1/ojuny-patches.1.gz" ] || fail flake.5.2 "missing the patches man page"
    printf '%s\n' "$out" >"$work/ojuny-patches-cli.out"
}

# INVENTORY: flake.5.4
test_flake_5_4() {
    local out
    out=$(cat "$work/ojuny-patches-cli.out")
    [ -x "$out/bin/ojuny-patches" ] || fail flake.5.4 "the package has no bin/ojuny-patches"
    [ -x "$out/libexec/ojuny-patches" ] || fail flake.5.4 "the package has no libexec/ojuny-patches"
}

# INVENTORY: flake.13.1
test_flake_13_1() {
    local copy=$work/flake-13-1 status=0
    copy_repo "$copy"
    sed -i 's/Usage: ojuny/Use: ojuny/' "$copy/src/ojuny-cli/lib/commands.sh"
    nix build "path:$copy#checks.x86_64-linux.ojuny-cli" --no-link --no-write-lock-file \
        --print-build-logs >"$work/flake-13-1.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.13.1 "the check accepted help output without Usage:"
}

# INVENTORY: flake.13.2
test_flake_13_2() {
    local copy=$work/flake-13-2 status=0
    copy_repo "$copy"
    sed -i '/nativeBuildInputs = \[ scdoc \];/a\  preFixup = "rm -rf $out/share/man";' \
        "$copy/lib/mk-cli.nix"
    nix build "path:$copy#checks.x86_64-linux.ojuny-cli" --no-link --no-write-lock-file \
        --print-build-logs >"$work/flake-13-2.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.13.2 "the check accepted a package with no compressed man page"
}

# INVENTORY: flake.13.3
test_flake_13_3() {
    local derivation
    derivation=$(nix derivation show "path:$repo#checks.x86_64-linux.ojuny-cli" \
        --no-write-lock-file)
    printf '%s' "$derivation" |
        jq -e '.derivations[].env.buildCommand | contains("export HOME=\"$(mktemp -d)\"")' \
            >/dev/null ||
        fail flake.13.3 "the check does not replace HOME"
    mkdir -p "$work/hostile-home/.config/ojuny"
    printf 'not a valid config\n' >"$work/hostile-home/.config/ojuny/ojuny.conf"
    HOME="$work/hostile-home" nix build "path:$repo#checks.x86_64-linux.ojuny-cli" \
        --no-link --no-write-lock-file >/dev/null ||
        fail flake.13.3 "the check failed with a caller HOME"
}

# INVENTORY: flake.14.1
test_flake_14_1() {
    local copy=$work/flake-14-1 status=0
    copy_repo "$copy"
    sed -i 's|^    printf .%s %s.*|    printf "patches %s\\n" "${OJUNY_VERSION:-unknown}"|' \
        "$copy/src/lib/common.sh"
    nix build "path:$copy#checks.x86_64-linux.ojuny-patches-cli" --no-link \
        --no-write-lock-file --print-build-logs >"$work/flake-14-1.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.14.1 "the check accepted a version without ojuny-patches"
}

# INVENTORY: flake.14.2
test_flake_14_2() {
    local copy=$work/flake-14-2 status=0
    copy_repo "$copy"
    sed -i '/nativeBuildInputs = \[ scdoc \];/a\  preFixup = "rm -rf $out/share/man";' \
        "$copy/lib/mk-cli.nix"
    nix build "path:$copy#checks.x86_64-linux.ojuny-patches-cli" --no-link \
        --no-write-lock-file --print-build-logs >"$work/flake-14-2.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.14.2 "the check accepted a package with no compressed man page"
}

# INVENTORY: flake.15.1
test_flake_15_1() {
    jq -e '.releases[.latest].packages["ojuny-cli"].program == "ojuny"' \
        "$repo/binary-url.json" >/dev/null ||
        fail flake.15.1 "the latest ojuny-cli program is not ojuny"
}

# INVENTORY: flake.15.2
test_flake_15_2() {
    jq -e '.releases[.latest].packages["ojuny-patches"].program == "ojuny-patches"' \
        "$repo/binary-url.json" >/dev/null ||
        fail flake.15.2 "the latest ojuny-patches program is not ojuny-patches"
}

# INVENTORY: flake.15.3
test_flake_15_3() {
    local copy=$work/flake-15-3 status=0
    copy_repo "$copy"
    jq '(.releases[.latest].packages["ojuny-cli"] |= del(.program))
        | (.releases[.latest].packages["ojuny-patches"] |= del(.program))' \
        "$copy/binary-url.json" >"$copy/binary-url.json.tmp"
    mv "$copy/binary-url.json.tmp" "$copy/binary-url.json"
    jq -e '.releases[.latest].packages["ojuny-cli"].program == "ojuny"' \
        "$copy/binary-url.json" >/dev/null && fail flake.15.3 "the fixture still records a program"
    nix build "path:$copy#checks.x86_64-linux.binary-programs" --no-link \
        --no-write-lock-file --print-build-logs >"$work/flake-15-3.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.15.3 "the check accepted a release with no program"
}

# INVENTORY: flake.16.1
test_flake_16_1() {
    local copy=$work/flake-16-1 status=0
    copy_repo "$copy"
    printf '\necho "$inventory_undefined_variable"\n' >>"$copy/src/lib/args.sh"
    nix build "path:$copy#checks.x86_64-linux.lint" --no-link --no-write-lock-file \
        --print-build-logs >"$work/flake-16-1.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.16.1 "lint accepted a shellcheck warning"
    grep -q "SC2154" "$work/flake-16-1.log" ||
        fail flake.16.1 "lint did not report the shellcheck warning"
}

# INVENTORY: flake.16.2
test_flake_16_2() {
    local copy=$work/flake-16-2 status=0
    copy_repo "$copy"
    printf '\nif true; then\n  echo ok\nfi\n' >>"$copy/src/lib/args.sh"
    nix build "path:$copy#checks.x86_64-linux.lint" --no-link --no-write-lock-file \
        --print-build-logs >"$work/flake-16-2.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.16.2 "lint accepted misformatted shell"
    grep -q "args.sh" "$work/flake-16-2.log" ||
        fail flake.16.2 "lint did not report the misformatted file"
}

# INVENTORY: flake.16.3
test_flake_16_3() {
    local copy=$work/flake-16-3 status=0
    copy_repo "$copy"
    sed -i 's/^\(  \)meta = {/\1meta={/' "$copy/lib/mk-cli.nix"
    nix build "path:$copy#checks.x86_64-linux.lint" --no-link --no-write-lock-file \
        --print-build-logs >"$work/flake-16-3.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.16.3 "lint accepted misformatted Nix"
}

# INVENTORY: flake.17.1
test_flake_17_1() {
    local derivation
    derivation=$(nix derivation show "path:$repo#checks.x86_64-linux.tests" \
        --no-write-lock-file)
    printf '%s' "$derivation" | jq -e '
        .derivations[].env.buildCommand
        | contains("OJUNY_BIN=") and contains("OJUNY_PATCHES_BIN=")
          and contains("-run.sh")' >/dev/null ||
        fail flake.17.1 "the tests check does not pass both package paths to tests/run.sh"
    nix build "path:$repo#checks.x86_64-linux.tests" --no-link --no-write-lock-file \
        >/dev/null || fail flake.17.1 "the tests check failed"
}

# INVENTORY: flake.17.3
test_flake_17_3() {
    local derivation tools name
    derivation=$(nix derivation show "path:$repo#checks.x86_64-linux.tests" \
        --no-write-lock-file)
    tools=$(printf '%s' "$derivation" | jq -r '.derivations[].inputs.drvs | keys[]')
    for name in bash coreutils findutils gawk gnugrep gnused git jq procps; do
        printf '%s\n' "$tools" | grep -q -- "-$name-" ||
            fail flake.17.3 "the tests check does not supply $name"
    done
}

# INVENTORY: flake.18.1
test_flake_18_1() {
    local copy=$work/flake-18-1
    copy_repo "$copy"
    (
        cd "$copy"
        bash ./scripts/gen-cli-reference.sh docs/cli-reference.md
    )
    cmp -s "$repo/docs/cli-reference.md" "$copy/docs/cli-reference.md" ||
        fail flake.18.1 "regeneration changed docs/cli-reference.md"
}

# INVENTORY: flake.18.2
test_flake_18_2() {
    local copy=$work/flake-18-2 status=0
    copy_repo "$copy"
    printf '\nhand edit\n' >>"$copy/docs/cli-reference.md"
    nix build "path:$copy#checks.x86_64-linux.cli-reference-current" --no-link \
        --no-write-lock-file --print-build-logs >"$work/flake-18-2.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail flake.18.2 "the check accepted a hand-edited reference"
}

# INVENTORY: flake.18.3
test_flake_18_3() {
    local derivation
    derivation=$(nix derivation show "path:$repo#checks.x86_64-linux.cli-reference-current" \
        --no-write-lock-file)
    printf '%s' "$derivation" | jq -e '
        .derivations[].env.buildCommand
        | contains("cp -r") and contains("chmod -R u+w work") and contains("cd work")' \
        >/dev/null ||
        fail flake.18.3 "the check does not regenerate inside a writable copy"
    nix build "path:$repo#checks.x86_64-linux.cli-reference-current" --no-link \
        --no-write-lock-file >/dev/null || fail flake.18.3 "the check failed"
}

# INVENTORY: build.4.2
test_build_4_2() {
    local copy=$work/build-4-2 status=0
    copy_repo "$copy"
    printf 'not a valid scd\n' >"$copy/src/ojuny-cli/man/ojuny.1.scd"
    nix build "path:$copy#packages.x86_64-linux.ojuny-cli" --no-link \
        --no-write-lock-file --print-build-logs >"$work/build-4-2.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail build.4.2 "the build accepted a malformed scd file"
    grep -q "Error at" "$work/build-4-2.log" || fail build.4.2 "scdoc did not report the malformed line"
}

# INVENTORY: build.6.3
test_build_6_3() {
    local copy=$work/build-6-3 status=0
    copy_repo "$copy"
    rm "$copy/src/ojuny-cli/lib/completion.sh"
    nix build "path:$copy#packages.x86_64-linux.ojuny-cli" --no-link \
        --no-write-lock-file --print-build-logs >"$work/build-6-3.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail build.6.3 "the build accepted a failing completion generator"
}

# INVENTORY: build.10.3
# INVENTORY: units.2.3
test_build_10_3() {
    local copy=$work/build-10-3 status=0
    copy_repo "$copy"
    sed -i 's/@ojuny@/ojuny/' "$copy/src/ojuny-cli/systemd/ojuny-ipc.service"
    nix build "path:$copy#packages.x86_64-linux.ojuny-cli" --no-link \
        --no-write-lock-file --print-build-logs >"$work/build-10-3.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail build.10.3 "the build accepted a unit without @ojuny@"
    grep -q "pattern @ojuny@ doesn't match anything" "$work/build-10-3.log" ||
        fail units.2.3 "substituteInPlace did not report the missing placeholder"
}

# INVENTORY: build.12.3
test_build_12_3() {
    local asset=$work/asset.bin status=0
    cat >"$asset" <<'EOF'
#!/bin/sh
if [ "$1" = "--extract" ]; then
    mkdir -p dat/nix/store
    printf '%s\n' 'startup line without an application path' \
        >dat/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-startup
fi
EOF
    chmod +x "$asset"
    nix build --impure --expr "
        let
          flake = builtins.getFlake \"path:$repo\";
          pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
        in
        pkgs.callPackage $repo/nix/binary.nix {
          fetchurl = _: $asset;
          name = \"demo\";
          file = \"demo.bin\";
          info = {
            repo = \"demo/repo\";
            system = \"x86_64-linux\";
            tag = \"v1\";
            version = \"1\";
            url = \"https://example.org/demo.bin\";
            hash = \"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=\";
          };
        }" --no-link --no-write-lock-file --print-build-logs \
        >"$work/build-12-3.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail build.12.3 "the build accepted a startup line with no application path"
    grep -q "binary: could not find the bundled application path" "$work/build-12-3.log" ||
        fail build.12.3 "the missing application path message is absent"
}

# INVENTORY: build.13.1
test_build_13_1() {
    local copy=$work/build-13-1 status=0
    copy_repo "$copy"
    jq '.system = "aarch64-linux"' "$copy/binary-url.json" >"$copy/binary-url.json.tmp"
    mv "$copy/binary-url.json.tmp" "$copy/binary-url.json"
    nix build --impure --expr "
        (builtins.getFlake \"path:$copy\").lib.mkBinary {
          system = \"x86_64-linux\";
          package = \"ojuny-cli\";
        }" --no-link --no-write-lock-file --print-build-logs \
        >"$work/build-13-1.log" 2>&1 || status=$?
    [ "$status" -ne 0 ] || fail build.13.1 "the binary package accepted a foreign system"
    grep -q "binary-url.json records a aarch64-linux binary, not x86_64-linux" \
        "$work/build-13-1.log" ||
        fail build.13.1 "the assertion message does not name the recorded and actual system"
    grep -q "ojuny-cli" "$work/build-13-1.log" || fail build.13.1 "the assertion does not name the package"
}

# INVENTORY: build.13.3
test_build_13_3() {
    local out
    out=$(build_attr "$repo" packages.x86_64-linux.ojuny-cli-binary)
    [ -x "$out/bin/ojuny" ] || fail build.13.3 "the matching system did not produce bin/ojuny"
}

test_flake_3_5
test_flake_4_2
test_flake_4_3
test_flake_4_4
test_flake_5_2
test_flake_5_4
test_flake_13_1
test_flake_13_2
test_flake_13_3
test_flake_14_1
test_flake_14_2
test_flake_15_1
test_flake_15_2
test_flake_15_3
test_flake_16_1
test_flake_16_2
test_flake_16_3
test_flake_17_1
test_flake_17_3
test_flake_18_1
test_flake_18_2
test_flake_18_3
test_build_4_2
test_build_6_3
test_build_10_3
test_build_12_3
test_build_13_1
test_build_13_3

printf 'compiler-builder tests passed (29 inventory IDs)\n'
