ojuny_rebuild_exec() {
    local mode="$1" flake="$2" host="$3"
    local nom_bin status

    if ojuny_is_dry_run; then
        printf 'ojuny: dry-run: nixos-rebuild %s --flake %q |& nom\n' "$mode" "$flake#$host" >&2
        return 0
    fi

    nom_bin="$(ojuny_nom_bin)"
    set +e
    nixos-rebuild "$mode" --flake "$flake#$host" |& "$nom_bin"
    status=$?
    set -e
    return "$status"
}

rebuild_run() {
    local mode="$1" flake host status=0

    flake="$(ojuny_flake_root)" || return
    host="$(ojuny_host_name)" || return
    if [ -z "${OJUNY_HOST:-}" ] && [ "$host" != "$(uname -n)" ]; then
        ojuny_err "no nixosConfigurations entry matches the hostname $(uname -n); use --host <name>"
        return "$OJUNY_EXIT_VALIDATION"
    fi

    ojuny_flake_context pending
    ojuny_rebuild_exec "$mode" "$flake" "$host" || status=$?
    ojuny_flake_result "$status"
    return "$status"
}

rebuild_switch() {
    rebuild_run switch
}

rebuild_boot() {
    rebuild_run boot
}

rebuild_test() {
    rebuild_run test
}

rebuild_rollback() {
    local status=0

    flake_rollback "$@" || status=$?
    return "$status"
}

rebuild_subtree() {
    local command="${1:-}"

    shift || true

    case "$command" in
    switch) rebuild_switch ;;
    boot) rebuild_boot ;;
    test) rebuild_test ;;
    rollback) rebuild_rollback "$@" ;;
    "")
        rebuild_switch
        ;;
    *)
        ojuny_usage_error "usage: ojuny rebuild [switch|boot|test|rollback [generation]]"
        return "$OJUNY_EXIT_USAGE"
        ;;
    esac
}
