#!/bin/sh
set -eu

if [ "${1:-}" = "--extract" ]; then
    store=dat/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-ojuny
    mkdir -p "$store/bin" "$store/share"
    printf '%s\n' '#!/bin/sh' 'exit 0' >"$store/bin/ojuny-cli"
    chmod +x "$store/bin/ojuny-cli"
    printf '%s\n' fixture >"$store/share/fixture"
    printf '%s\n' 'startup /nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-ojuny/bin/ojuny-cli' \
        >dat/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-startup
    printf '%s\n' 'set -eu' >dat/env
    printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$*"' >dat/run
    chmod +x dat/run
fi
