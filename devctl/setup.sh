#!/usr/bin/env bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="$SCRIPT_DIR/lib"
TASKS_DIR="$SCRIPT_DIR/tasks"

# Shared helpers live in lib/ so the menu stays thin and easy to extend.
source "$LIB_DIR/utils.sh"
source "$LIB_DIR/ui.sh"

run_task() {
	local task_script="$1"
	local task_label="$2"

	if [[ ! -f "$task_script" ]]; then
		devctl_error "Task script not found: $task_script"
		devctl_pause
		return 1
	fi

	bash "$task_script"
	devctl_pause_after_task "$task_label"
}

main_menu() {
	while true; do
		devctl_clear_screen
		devctl_print_header
		devctl_print_menu

		choice="$(devctl_prompt_choice)"

		case "$choice" in
			1)
				run_task "$TASKS_DIR/full_setup.sh" "Full Setup"
				;;
			2)
				run_task "$TASKS_DIR/system_setup.sh" "System Setup"
				;;
			3)
				run_task "$TASKS_DIR/project_setup.sh" "Project Setup"
				;;
			4)
				run_task "$TASKS_DIR/docker_setup.sh" "Docker Setup"
				;;
			5|q|Q|quit|exit)
				devctl_info "Exiting devctl."
				exit 0
				;;
			*)
				devctl_error "Invalid selection. Choose a number from 1 to 5."
				devctl_pause
				;;
		esac
	done
}

main_menu
