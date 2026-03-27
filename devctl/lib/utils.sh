#!/usr/bin/env bash

DEVCTL_UTILS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEVCTL_ROOT_DIR="$(cd "$DEVCTL_UTILS_DIR/.." && pwd)"
DEVCTL_LOG_DIR="$DEVCTL_ROOT_DIR/logs"
DEVCTL_LOG_FILE="$DEVCTL_LOG_DIR/setup.log"
DEVCTL_NONINTERACTIVE="${DEVCTL_NONINTERACTIVE:-false}"
DEVCTL_ASSUME_YES="${DEVCTL_ASSUME_YES:-false}"
DEVCTL_CONFIG_FILE="${DEVCTL_CONFIG_FILE:-}"
DEVCTL_REMAINING_ARGS=()

devctl_enable_auto_mode() {
	DEVCTL_NONINTERACTIVE=true
	export DEVCTL_NONINTERACTIVE
}

devctl_enable_yes_mode() {
	DEVCTL_NONINTERACTIVE=true
	DEVCTL_ASSUME_YES=true
	export DEVCTL_NONINTERACTIVE
	export DEVCTL_ASSUME_YES
}

devctl_is_noninteractive() {
	[[ "$DEVCTL_NONINTERACTIVE" == "true" || "$DEVCTL_ASSUME_YES" == "true" ]]
}

devctl_assume_yes() {
	[[ "$DEVCTL_ASSUME_YES" == "true" ]]
}

devctl_parse_global_flags() {
	DEVCTL_REMAINING_ARGS=()

	while [[ $# -gt 0 ]]; do
		case "$1" in
			--yes)
				devctl_enable_yes_mode
				;;
			--auto)
				devctl_enable_auto_mode
				;;
			--config)
				if [[ -n "${2:-}" ]]; then
					DEVCTL_CONFIG_FILE="$2"
					export DEVCTL_CONFIG_FILE
					shift
				fi
				;;
			--config=*)
				DEVCTL_CONFIG_FILE="${1#*=}"
				export DEVCTL_CONFIG_FILE
				;;
			--)
				shift
				while [[ $# -gt 0 ]]; do
					DEVCTL_REMAINING_ARGS+=("$1")
					shift
					done
				break
				;;
			-*)
				DEVCTL_REMAINING_ARGS+=("$1")
				;;
			*)
				DEVCTL_REMAINING_ARGS+=("$1")
				;;
		esac
		shift
	done

	export DEVCTL_NONINTERACTIVE
	export DEVCTL_ASSUME_YES
	export DEVCTL_CONFIG_FILE
}

devctl_resolve_config_file() {
	local candidate
	local candidates=(
		"${DEVCTL_CONFIG_FILE:-}"
		"$PWD/devctl.conf"
		"$PWD/.devctl.conf"
		"$DEVCTL_ROOT_DIR/devctl.conf"
		"$DEVCTL_ROOT_DIR/.devctl.conf"
		"$HOME/.config/devctl/config"
		"$HOME/.config/devctl/devctl.conf"
	)

	for candidate in "${candidates[@]}"; do
		if [[ -n "$candidate" && -f "$candidate" ]]; then
			printf '%s' "$candidate"
			return 0
		fi
	done

	return 0
}

devctl_load_config_file() {
	local config_file="${1:-}"

	if [[ -z "$config_file" ]]; then
		return 0
	fi

	if [[ -f "$config_file" ]]; then
		# shellcheck disable=SC1090
		set -a
		source "$config_file"
		set +a
		log_info "Loaded config file: $config_file"
	fi
}

devctl_init_runtime() {
	local config_file

	devctl_parse_global_flags "$@"
	config_file="$(devctl_resolve_config_file)"
	if [[ -n "$config_file" ]]; then
		devctl_load_config_file "$config_file"
	fi
}

devctl_value_from_env_vars() {
	local variable_name
	local value

	for variable_name in "$@"; do
		if [[ -z "$variable_name" ]]; then
			continue
		fi

		if [[ -n "${!variable_name+x}" ]]; then
			value="${!variable_name}"
			if [[ -n "$value" ]]; then
				printf '%s' "$value"
				return 0
			fi
		fi
	done

	return 1
}

devctl_generate_secret() {
	local length="${1:-32}"

	tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$length"
}

devctl_log_init() {
	mkdir -p "$DEVCTL_LOG_DIR"
	: >> "$DEVCTL_LOG_FILE"
}

devctl_log_timestamp() {
	date '+%Y-%m-%d %H:%M:%S'
}

devctl_log_write() {
	local level="$1"
	local message="$2"
	local line

	line="[$(devctl_log_timestamp)] [$level] $message"
	printf '%s\n' "$line" | tee -a "$DEVCTL_LOG_FILE"
}

log_info() {
	devctl_log_write INFO "$*"
}

log_warn() {
	devctl_log_write WARN "$*"
}

log_error() {
	devctl_log_write ERROR "$*" >&2
}

devctl_info() {
	log_info "$*"
}

devctl_warn() {
	log_warn "$*"
}

devctl_error() {
	log_error "$*"
}

devctl_pause() {
	if devctl_is_noninteractive; then
		return 0
	fi

	printf 'Press Enter to continue...'
	read -r _
}

devctl_pause_after_task() {
	printf '\n%s completed.\n' "$1"
	devctl_pause
}

devctl_run_task_stub() {
	local task_name="$1"

	log_info "Running ${task_name}..."
	log_info "No task steps are implemented yet, so this run is safe and idempotent."
}

devctl_log_init
