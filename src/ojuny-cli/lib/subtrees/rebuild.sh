ojuny_rebuild_hold_enabled() {
    case "${OJUNY_REBUILD_HOLD:-auto}" in
    0) return 1 ;;
    1) return 0 ;;
    esac
    ojuny_is_json && return 1
    ojuny_is_dry_run && return 1
    [ -t 0 ] && [ -t 2 ]
}

ojuny_rebuild_hold() {
    ojuny_rebuild_hold_enabled || return 0
    if [ -n "${OJUNY_REBUILD_HOLD_COMMAND:-}" ]; then
        ojuny_exec bash -lc "$OJUNY_REBUILD_HOLD_COMMAND" || true
        return 0
    fi
    printf '\nPress Enter to close...' >&2
    read -r _ || true
}

ojuny_rebuild_exec() {
    local mode="$1" flake="$2" host="$3"
    local status

    if ojuny_is_dry_run; then
        printf 'ojuny: dry-run: nixos-rebuild %s --flake %q |& nom\n' "$mode" "$flake#$host" >&2
        return 0
    fi

    set +e
    nixos-rebuild "$mode" --flake "$flake#$host" |& nom
    status=$?
    set -e
    return "$status"
}

rebuild_run() {
    local mode="$1" flake host status=0

    ojuny_require_command nom
    flake="$(ojuny_flake_root)" || return
    host="$(ojuny_host_name)" || return

    ojuny_flake_context pending
    ojuny_rebuild_exec "$mode" "$flake" "$host" || status=$?
    ojuny_flake_result "$status"
    ojuny_rebuild_hold
    return "$status"
}

rebuild_switch() {
    rebuild_run switch
}

rebuild_boot() {
    rebuild_run boot
}

rebuild_rollback() {
    local status=0

    flake_rollback "$@" || status=$?
    ojuny_rebuild_hold
    return "$status"
}

rebuild_subtree() {
    local command hold="${OJUNY_REBUILD_HOLD:-auto}"

    while [ "${1:-}" = "--hold" ] || [ "${1:-}" = "--no-hold" ]; do
        case "$1" in
        --hold) hold=1 ;;
        --no-hold) hold=0 ;;
        esac
        shift
    done
    export OJUNY_REBUILD_HOLD="$hold"
    command="${1:-}"
    shift || true

    case "$command" in
    switch) rebuild_switch ;;
    boot) rebuild_boot ;;
    rollback) rebuild_rollback "$@" ;;
    "")
        rebuild_switch
        ;;
    *)
        ojuny_usage_error "usage: ojuny rebuild [--hold|--no-hold] [switch|boot|rollback [generation]]"
        return "$OJUNY_EXIT_USAGE"
        ;;
    esac
}
