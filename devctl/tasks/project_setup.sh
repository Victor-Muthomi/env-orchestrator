#!/usr/bin/env bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/utils.sh"
source "$SCRIPT_DIR/../lib/project.sh"

run_project_task() {
	devctl_log_init
	devctl_section_header "Project Setup"
	log_info "Starting project setup."
	run_project_setup "$1"
	log_info "Project setup finished."
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	devctl_init_runtime "$@"
	set -- "${DEVCTL_REMAINING_ARGS[@]}"
	run_project_task "${1:-$PWD}"
fi
