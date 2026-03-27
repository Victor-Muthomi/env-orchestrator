#!/usr/bin/env bash

set -e

WORKSPACE_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$WORKSPACE_SCRIPT_DIR/utils.sh"
source "$WORKSPACE_SCRIPT_DIR/ui.sh"

devctl_workspace_expand_path() {
	local input_path="${1:-}"

	case "$input_path" in
		~)
			printf '%s' "$HOME"
			;;
		~/*)
			printf '%s/%s' "$HOME" "${input_path#~/}"
			;;
		*)
			printf '%s' "$input_path"
			;;
	esac
}

devctl_workspace_resolve_root() {
	local workspace_dir="${1:-~/workspace}"
	local resolved_dir

	resolved_dir="$(devctl_workspace_expand_path "$workspace_dir")"

	if [[ -e "$resolved_dir" && ! -d "$resolved_dir" ]]; then
		log_error "Workspace path exists and is not a directory: $resolved_dir"
		return 1
	fi

	printf '%s' "$resolved_dir"
}

devctl_workspace_prompt_path() {
	local default_path="${1:-~/workspace}"
	local input_path

	if input_path="$(devctl_value_from_env_vars DEVCTL_WORKSPACE_DIR)"; then
		printf '%s' "$input_path"
		return 0
	fi

	if devctl_is_noninteractive; then
		printf '%s' "$default_path"
		return 0
	fi

	printf 'Workspace directory [%s]: ' "$default_path" >&2
	read -r input_path
	printf '%s' "${input_path:-$default_path}"
}

devctl_workspace_prompt_custom_dirs() {
	local default_dirs="backend,frontend,tools"
	local input_dirs

	if input_dirs="$(devctl_value_from_env_vars DEVCTL_WORKSPACE_DIRS)"; then
		printf '%s' "$input_dirs"
		return 0
	fi

	if devctl_is_noninteractive; then
		printf '%s' "$default_dirs"
		return 0
	fi

	printf 'Custom subdirectories (comma-separated) [%s]: ' "$default_dirs" >&2
	read -r input_dirs
	printf '%s' "${input_dirs:-$default_dirs}"
}

devctl_workspace_validate_dir_name() {
	local dir_name="$1"

	[[ -n "$dir_name" && "$dir_name" != /* && "$dir_name" != *'..'* ]]
}

devctl_workspace_create_dirs() {
	local workspace_dir="$1"
	shift
	local dir_name

	mkdir -p "$workspace_dir"

	for dir_name in "$@"; do
		if ! devctl_workspace_validate_dir_name "$dir_name"; then
			log_error "Invalid workspace subdirectory name: $dir_name"
			return 1
		fi

		if [[ -e "$workspace_dir/$dir_name" && ! -d "$workspace_dir/$dir_name" ]]; then
			log_error "Path exists and is not a directory: $workspace_dir/$dir_name"
			return 1
		fi

		mkdir -p "$workspace_dir/$dir_name"
		log_info "Ensured directory exists: $workspace_dir/$dir_name"
	done
}

run_workspace_setup() {
	local workspace_input workspace_dir custom_structure_response custom_dirs_input
	local -a directories

	devctl_log_init
	workspace_input="$(devctl_workspace_prompt_path)"
	workspace_dir="$(devctl_workspace_resolve_root "$workspace_input")"

	if [[ ! -d "$workspace_dir" ]]; then
		mkdir -p "$workspace_dir"
		log_info "Created workspace directory: $workspace_dir"
	else
		log_info "Workspace directory already exists: $workspace_dir"
	fi

	directories=(backend frontend tools)
	if devctl_confirm "Customize workspace structure?" N; then
		custom_dirs_input="$(devctl_workspace_prompt_custom_dirs)"
		IFS=',' read -r -a directories <<< "$custom_dirs_input"
		local -a filtered_dirs=()
		for custom_structure_response in "${directories[@]}"; do
			custom_structure_response="${custom_structure_response//[[:space:]]/}"
			if [[ -n "$custom_structure_response" ]]; then
				filtered_dirs+=("$custom_structure_response")
			fi
		done
		directories=("${filtered_dirs[@]}")
	fi

	devctl_workspace_create_dirs "$workspace_dir" "${directories[@]}"
	log_info "Workspace setup complete: $workspace_dir"
	printf 'Workspace ready at %s\n' "$workspace_dir"
}

devctl_workspace_resolve_and_create() {
	local workspace_dir

	workspace_dir="$(devctl_workspace_resolve_root "${1:-~/workspace}")"
	if [[ ! -d "$workspace_dir" ]]; then
		mkdir -p "$workspace_dir"
		log_info "Created workspace directory: $workspace_dir"
	else
		log_info "Workspace directory already exists: $workspace_dir"
	fi

	printf '%s' "$workspace_dir"
}
