#!/usr/bin/env bash

DEVCTL_UTILS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEVCTL_ROOT_DIR="$(cd "$DEVCTL_UTILS_DIR/.." && pwd)"
DEVCTL_LOG_DIR="$DEVCTL_ROOT_DIR/logs"
DEVCTL_LOG_FILE="$DEVCTL_LOG_DIR/setup.log"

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
