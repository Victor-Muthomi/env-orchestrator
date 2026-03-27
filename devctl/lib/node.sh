#!/usr/bin/env bash

set -e

NODE_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$NODE_SCRIPT_DIR/utils.sh"

devctl_node_require_apt() {
	if ! command -v apt-get >/dev/null 2>&1; then
		log_error "apt-get is required to install Node.js packages."
		return 1
	fi
}

devctl_node_check_command() {
	command -v "$1" >/dev/null 2>&1
}

devctl_node_installed() {
	devctl_node_check_command node && devctl_node_check_command npm
}

devctl_node_yarn_installed() {
	devctl_node_check_command yarn || devctl_node_check_command yarnpkg
}

devctl_node_install_base_packages() {
	local packages=(nodejs npm)

	if devctl_node_installed; then
		log_info "Node.js and npm are already installed."
		return 0
	fi

	log_info "Installing Node.js base packages: ${packages[*]}"
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo apt-get update
			sudo apt-get install -y "${packages[@]}"
		else
			log_error "Root privileges or sudo are required to install Node.js packages."
			return 1
		fi
	else
		apt-get update
		apt-get install -y "${packages[@]}"
	fi
}

devctl_node_install_yarn() {
	if devctl_node_yarn_installed; then
		log_info "Yarn is already installed."
		return 0
	fi

	log_info "Installing Yarn package."
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo apt-get install -y yarnpkg
		else
			log_error "Root privileges or sudo are required to install Yarn."
			return 1
		fi
	else
		apt-get install -y yarnpkg
	fi
}

devctl_node_print_versions() {
	log_info "Node.js version: $(node --version)"
	log_info "npm version: $(npm --version)"
	if devctl_node_yarn_installed; then
		if devctl_node_check_command yarn; then
			log_info "Yarn version: $(yarn --version)"
		else
			log_info "Yarn version: $(yarnpkg --version)"
		fi
	fi
}

setup_node() {
	local install_yarn="${1:-false}"

	devctl_log_init
	devctl_node_require_apt

	if ! devctl_node_installed; then
		devctl_node_install_base_packages
	else
		log_info "Node.js and npm are already installed."
	fi

	if [[ "$install_yarn" == "true" || "$install_yarn" == "1" || "$install_yarn" == "yes" ]]; then
		devctl_node_install_yarn
	else
		log_info "Skipping Yarn installation."
	fi

	devctl_node_print_versions
	log_info "Node setup complete."
}
