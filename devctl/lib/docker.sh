#!/usr/bin/env bash

set -e

DOCKER_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DOCKER_SCRIPT_DIR/utils.sh"

devctl_docker_require_apt() {
	if ! command -v apt-get >/dev/null 2>&1; then
		log_error "apt-get is required to install Docker."
		return 1
	fi
}

devctl_docker_detect_debian_like() {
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

devctl_docker_package_installed() {
	dpkg -s "$1" >/dev/null 2>&1
}

devctl_docker_install_packages() {
	local packages=(docker.io docker-compose-plugin)
	local missing_packages=()
	local package

	for package in "${packages[@]}"; do
		if devctl_docker_package_installed "$package"; then
			log_info "Package already installed: $package"
		else
			missing_packages+=("$package")
		fi
	done

	if [[ ${#missing_packages[@]} -eq 0 ]]; then
		log_info "Docker packages are already installed."
		return 0
	fi

	log_info "Installing Docker packages: ${missing_packages[*]}"
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo apt-get update
			sudo apt-get install -y "${missing_packages[@]}"
		else
			log_error "Root privileges or sudo are required to install Docker."
			return 1
		fi
	else
		apt-get update
		apt-get install -y "${missing_packages[@]}"
	fi
}

devctl_docker_service_command() {
	if command -v systemctl >/dev/null 2>&1; then
		printf 'systemctl'
		return 0
	fi

	if command -v service >/dev/null 2>&1; then
		printf 'service'
		return 0
	fi

	return 1
}

devctl_docker_start_service() {
	local service_command

	if ! service_command="$(devctl_docker_service_command)"; then
		log_warn "No supported service manager found. Docker service start skipped."
		return 0
	fi

	case "$service_command" in
		systemctl)
			if systemctl is-active --quiet docker; then
				log_info "Docker service is already running."
			else
				log_info "Starting Docker service."
				if [[ "$EUID" -ne 0 ]] && command -v sudo >/dev/null 2>&1; then
					sudo systemctl enable --now docker
				else
					systemctl enable --now docker
				fi
			fi
			;;
		service)
			log_info "Starting Docker service via service command."
			if [[ "$EUID" -ne 0 ]] && command -v sudo >/dev/null 2>&1; then
				sudo service docker start
			else
				service docker start
			fi
			;;
	esac
}

devctl_docker_current_user() {
	if [[ -n "${SUDO_USER:-}" ]]; then
		printf '%s' "$SUDO_USER"
	else
		whoami
	fi
}

devctl_docker_user_in_group() {
	local user_name="$1"

	id -nG "$user_name" 2>/dev/null | tr ' ' '\n' | grep -qx docker
}

devctl_docker_add_user_to_group() {
	local user_name

	user_name="$(devctl_docker_current_user)"
	if devctl_docker_user_in_group "$user_name"; then
		log_info "User already in docker group: $user_name"
		return 0
	fi

	log_info "Adding user to docker group: $user_name"
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo usermod -aG docker "$user_name"
		else
			log_error "Root privileges or sudo are required to modify group membership."
			return 1
		fi
	else
		usermod -aG docker "$user_name"
	fi
}

devctl_docker_verify_installation() {
	if ! command -v docker >/dev/null 2>&1; then
		log_error "Docker command is not available."
		return 1
	fi

	log_info "Docker version: $(docker --version)"

	if docker compose version >/dev/null 2>&1; then
		log_info "Docker Compose version: $(docker compose version --short 2>/dev/null || docker compose version)"
	elif command -v docker-compose >/dev/null 2>&1; then
		log_info "Docker Compose version: $(docker-compose --version)"
	else
		log_warn "Docker Compose command was not found after installation."
	fi
}

devctl_docker_find_compose_file() {
	local project_dir="${1:-$PWD}"

	for candidate in "$project_dir/docker-compose.yml" "$project_dir/docker-compose.yaml" "$project_dir/compose.yml" "$project_dir/compose.yaml"; do
		if [[ -f "$candidate" ]]; then
			printf '%s' "$candidate"
			return 0
		fi
	done

	return 1
}

devctl_docker_start_compose_services() {
	local project_dir="${1:-$PWD}"
	local compose_file
	local confirm_mode="${2:-prompt}"

	if ! compose_file="$(devctl_docker_find_compose_file "$project_dir")"; then
		log_info "No compose file found in $project_dir. Skipping compose startup."
		return 0
	fi

	if [[ "$confirm_mode" == "prompt" ]] && ! devctl_confirm "Start services from ${compose_file}?" N; then
		log_info "Skipped compose startup."
		return 0
	fi

	log_info "Starting compose services from: $compose_file"
	(
		cd "$project_dir"
		if docker compose version >/dev/null 2>&1; then
			docker compose up -d
		elif command -v docker-compose >/dev/null 2>&1; then
			docker-compose up -d
		else
			log_error "No docker compose command is available."
			return 1
		fi
	)
}

setup_docker() {
	local project_dir="${1:-$PWD}"
	local start_compose="${2:-prompt}"
	local compose_file

	devctl_log_init
	devctl_docker_require_apt
	devctl_docker_detect_debian_like
	devctl_docker_install_packages
	devctl_docker_start_service
	devctl_docker_add_user_to_group
	devctl_docker_verify_installation

	if compose_file="$(devctl_docker_find_compose_file "$project_dir" 2>/dev/null)"; then
		if [[ "$start_compose" == "prompt" ]]; then
			if devctl_confirm "Start services from ${compose_file}?" N; then
				start_compose="true"
			else
				start_compose="false"
			fi
		fi
	else
		compose_file=""
	fi

	if [[ "$start_compose" == "true" || "$start_compose" == "1" || "$start_compose" == "yes" ]]; then
		devctl_docker_start_compose_services "$project_dir" confirmed
	else
		log_info "Skipping compose startup."
	fi

	log_info "Docker setup complete."
	printf 'Docker setup complete. Restart your session to use docker without sudo if group membership changed.\n'
}
