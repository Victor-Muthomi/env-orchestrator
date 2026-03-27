#!/usr/bin/env bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/utils.sh"
source "$SCRIPT_DIR/../lib/system.sh"

run_system_task() {
	devctl_log_init
	devctl_section_header "System Setup"
	log_info "Starting system setup."
	run_system_setup
	log_info "System setup finished."
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	devctl_init_runtime "$@"
	set -- "${DEVCTL_REMAINING_ARGS[@]}"
	run_system_task "$@"
fi
