#!/usr/bin/env bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/utils.sh"
source "$SCRIPT_DIR/../lib/system.sh"
source "$SCRIPT_DIR/../lib/git.sh"
source "$SCRIPT_DIR/../lib/workspace.sh"
source "$SCRIPT_DIR/../lib/project.sh"
source "$SCRIPT_DIR/../lib/db.sh"
source "$SCRIPT_DIR/../lib/env.sh"

devctl_full_setup_step() {
	local step_label="$1"
	shift

	log_info "$step_label"
	"$@"
}

run_full_setup() {
	local workspace_dir

	devctl_log_init
	devctl_section_header "Full Setup"

	devctl_full_setup_step "Step 1/6: System setup" run_system_setup

	devctl_full_setup_step "Step 2/6: Git setup" run_git_identity_setup

	log_info "Step 3/6: Workspace setup"
	workspace_dir="$(devctl_workspace_prompt_path)"
	workspace_dir="$(devctl_workspace_resolve_and_create "$workspace_dir")"
	devctl_workspace_create_dirs "$workspace_dir" backend frontend tools

	devctl_full_setup_step "Step 4/6: Project setup" run_project_setup "$workspace_dir"

	devctl_full_setup_step "Step 5/6: Database setup" run_db_setup

	devctl_full_setup_step "Step 6/6: Environment setup" run_env_setup "$workspace_dir"

	log_info "Full setup complete."
	printf 'Full setup complete for %s\n' "$workspace_dir"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	devctl_init_runtime "$@"
	set -- "${DEVCTL_REMAINING_ARGS[@]}"
	run_full_setup "$@"
fi
