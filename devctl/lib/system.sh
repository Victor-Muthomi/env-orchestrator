#!/usr/bin/env bash

set -e

SYSTEM_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SYSTEM_SCRIPT_DIR/utils.sh"

devctl_require_apt() {
	if ! command -v apt-get >/dev/null 2>&1; then
		log_error "apt-get is required for system setup."
		return 1
	fi
}

devctl_detect_debian_like() {
	if [[ ! -r /etc/os-release ]]; then
		log_error "Unable to detect the Linux distribution. /etc/os-release is missing."
		return 1
	fi

	# shellcheck disable=SC1091
	source /etc/os-release

	case " ${ID:-} ${ID_LIKE:-} " in
		*" debian "*|*" ubuntu "*)
			return 0
			;;
		*)
			log_error "Unsupported distribution: ${PRETTY_NAME:-unknown}. Debian/Ubuntu-based systems are required."
			return 1
			;;
	esac
}

devctl_package_installed() {
	dpkg -s "$1" >/dev/null 2>&1
}

devctl_install_package() {
	local package_name="$1"
	local installer=(apt-get install -y "$package_name")

	if devctl_package_installed "$package_name"; then
		log_info "Package already installed: $package_name"
		return 0
	fi

	log_info "Installing package: $package_name"
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo "${installer[@]}"
		else
			log_error "Root privileges or sudo are required to install $package_name."
			return 1
		fi
	else
		"${installer[@]}"
	fi
}

run_system_setup() {
	local packages=(git curl build-essential unzip)
	local missing_packages=()
	local package

	devctl_log_init
	devctl_require_apt
	devctl_detect_debian_like

	for package in "${packages[@]}"; do
		if devctl_package_installed "$package"; then
			log_info "Package already installed: $package"
		else
			missing_packages+=("$package")
		fi
	done

	if [[ ${#missing_packages[@]} -eq 0 ]]; then
		log_info "System setup complete. No package changes were needed."
		return 0
	fi

	log_info "Updating package index before installing missing packages."
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo apt-get update
		else
			log_error "Root privileges or sudo are required to update package lists."
			return 1
		fi
	else
		apt-get update
	fi

	for package in "${missing_packages[@]}"; do
		devctl_install_package "$package"
	done

	log_info "System setup complete."
}
