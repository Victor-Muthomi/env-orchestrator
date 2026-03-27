#!/usr/bin/env bash

set -e

PYTHON_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$PYTHON_SCRIPT_DIR/utils.sh"

devctl_require_python3() {
	if ! command -v python3 >/dev/null 2>&1; then
		log_error "python3 is not installed."
		return 1
	fi
}

devctl_python_project_root() {
	local project_dir="${1:-$PWD}"
	if [[ ! -d "$project_dir" ]]; then
		log_error "Project directory not found: $project_dir"
		return 1
	fi
	printf '%s' "$project_dir"
}

devctl_python_venv_path() {
	local project_dir="$1"
	printf '%s/.venv' "$project_dir"
}

devctl_python_venv_python() {
	local venv_path="$1"
	printf '%s/bin/python' "$venv_path"
}

devctl_python_venv_exists() {
	local venv_path="$1"
	[[ -x "$(devctl_python_venv_python "$venv_path")" ]]
}

devctl_install_python3_venv() {
	if python3 -m venv --help >/dev/null 2>&1; then
		return 0
	fi

	if ! command -v apt-get >/dev/null 2>&1; then
		log_error "python3-venv is missing and apt-get is not available to install it."
		return 1
	fi

	log_warn "python3-venv is missing. Installing it with apt."
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo apt-get update
			sudo apt-get install -y python3-venv
		else
			log_error "Root privileges or sudo are required to install python3-venv."
			return 1
		fi
	else
		apt-get update
		apt-get install -y python3-venv
	fi
}

devctl_python_create_venv() {
	local project_dir="$1"
	local venv_path

	venv_path="$(devctl_python_venv_path "$project_dir")"
	if devctl_python_venv_exists "$venv_path"; then
		log_info "Virtual environment already exists: $venv_path"
		return 0
	fi

	log_info "Creating virtual environment: $venv_path"
	python3 -m venv "$venv_path"
}

devctl_python_upgrade_pip() {
	local venv_path="$1"
	local venv_python

	venv_python="$(devctl_python_venv_python "$venv_path")"
	log_info "Upgrading pip in: $venv_path"
	"$venv_python" -m pip install --upgrade pip
}

devctl_python_install_requirements() {
	local project_dir="$1"
	local venv_path
	local requirements_file
	local venv_python

	venv_path="$(devctl_python_venv_path "$project_dir")"
	requirements_file="$project_dir/requirements.txt"
	venv_python="$(devctl_python_venv_python "$venv_path")"

	if [[ ! -f "$requirements_file" ]]; then
		log_info "No requirements.txt found in: $project_dir"
		return 0
	fi

	log_info "Installing Python requirements from: $requirements_file"
	"$venv_python" -m pip install -r "$requirements_file"
}

run_python_setup() {
	local project_dir venv_path

	devctl_log_init
	devctl_require_python3
	devctl_install_python3_venv

	project_dir="$(devctl_python_project_root "${1:-$PWD}")"
	venv_path="$(devctl_python_venv_path "$project_dir")"

	devctl_python_create_venv "$project_dir"
	devctl_python_upgrade_pip "$venv_path"
	devctl_python_install_requirements "$project_dir"

	log_info "Python setup complete for: $project_dir"
}
