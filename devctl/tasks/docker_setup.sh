#!/usr/bin/env bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/utils.sh"
source "$SCRIPT_DIR/../lib/docker.sh"

run_docker_task() {
	devctl_log_init
	devctl_section_header "Docker Setup"
	log_info "Starting Docker setup."
	setup_docker "${1:-$PWD}"
	log_info "Docker setup finished."
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	devctl_init_runtime "$@"
	set -- "${DEVCTL_REMAINING_ARGS[@]}"
	run_docker_task "${1:-$PWD}"
fi
