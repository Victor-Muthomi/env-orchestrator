#!/usr/bin/env bash

set -e

GIT_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$GIT_SCRIPT_DIR/utils.sh"
source "$GIT_SCRIPT_DIR/ui.sh"

devctl_git_global_value() {
	git config --global --get "$1" 2>/dev/null || true
}

devctl_git_set_global() {
	local key="$1"
	local value="$2"
	local current_value

	current_value="$(devctl_git_global_value "$key")"
	if [[ -n "$current_value" && "$current_value" != "$value" ]]; then
		if ! devctl_confirm "Update git global ${key} from '${current_value}' to '${value}'?" N; then
			log_info "Kept existing git global ${key}: ${current_value}"
			return 0
		fi
	fi

	git config --global "$key" "$value"
	log_info "Configured git global ${key}: ${value}"
}

devctl_require_git_commands() {
	local command_name

	for command_name in git ssh-keygen ssh-add ssh-agent; do
		if ! command -v "$command_name" >/dev/null 2>&1; then
			log_error "Required command not found: $command_name"
			return 1
		fi
	done
}

devctl_prompt_git_identity() {
	local current_name current_email name email

	current_name="$(devctl_git_global_value user.name)"
	current_email="$(devctl_git_global_value user.email)"

	name="${DEVCTL_GIT_NAME:-$current_name}"
	email="${DEVCTL_GIT_EMAIL:-$current_email}"

	if devctl_is_noninteractive; then
		if [[ -z "$name" || -z "$email" ]]; then
			log_error "Git name and email are required in non-interactive mode."
			return 1
		fi

		DEVCTL_GIT_NAME="$name"
		DEVCTL_GIT_EMAIL="$email"
		return 0
	fi

	printf 'Git name [%s]: ' "${current_name:-not set}" >&2
	read -r name
	name="${name:-$current_name}"

	printf 'Git email [%s]: ' "${current_email:-not set}" >&2
	read -r email
	email="${email:-$current_email}"

	if [[ -z "$name" || -z "$email" ]]; then
		log_error "Git name and email are required."
		return 1
	fi

	DEVCTL_GIT_NAME="$name"
	DEVCTL_GIT_EMAIL="$email"
}

devctl_ssh_agent_running() {
	[[ -n "${SSH_AUTH_SOCK:-}" && -S "${SSH_AUTH_SOCK:-}" ]]
}

devctl_ensure_ssh_agent() {
	if devctl_ssh_agent_running; then
		return 0
	fi

	if [[ -n "${SSH_AGENT_PID:-}" ]] && kill -0 "$SSH_AGENT_PID" 2>/dev/null; then
		return 0
	fi

	eval "$(ssh-agent -s)" >/dev/null
	log_info "Started ssh-agent."
}

devctl_ensure_ssh_key() {
	local key_path="$1"
	local key_comment="$2"

	if [[ -f "$key_path" && -f "${key_path}.pub" ]]; then
		log_info "SSH key already exists: $key_path"
		return 0
	fi

	mkdir -p "$HOME/.ssh"
	chmod 700 "$HOME/.ssh"

	log_info "Generating SSH key: $key_path"
	ssh-keygen -t ed25519 -C "$key_comment" -f "$key_path" -N ""
	chmod 600 "$key_path"
	chmod 644 "${key_path}.pub"
}

devctl_add_ssh_key_to_agent() {
	local key_path="$1"
	local public_key_contents

	public_key_contents="$(cat "${key_path}.pub")"

	if ssh-add -l >/dev/null 2>&1; then
		if ssh-add -L 2>/dev/null | grep -Fqx "$public_key_contents"; then
			log_info "SSH key already loaded in agent: $key_path"
			return 0
		fi
	fi

	log_info "Adding SSH key to agent: $key_path"
	ssh-add "$key_path"
}

devctl_display_public_key() {
	local public_key_path="$1"

	devctl_section_header "Public SSH Key"
	cat "$public_key_path"
	printf '\n'
	log_info "Public key displayed from ${public_key_path}"
}

run_git_identity_setup() {
	local name email key_path public_key_path

	devctl_log_init
	devctl_require_git_commands
	devctl_section_header "Git Identity Setup"

	devctl_prompt_git_identity
	name="$DEVCTL_GIT_NAME"
	email="$DEVCTL_GIT_EMAIL"

	devctl_git_set_global user.name "$name"
	devctl_git_set_global user.email "$email"

	key_path="$HOME/.ssh/id_ed25519"
	public_key_path="${key_path}.pub"

	devctl_ensure_ssh_key "$key_path" "$email"
	devctl_ensure_ssh_agent
	devctl_add_ssh_key_to_agent "$key_path"
	devctl_display_public_key "$public_key_path"

	log_info "Git identity setup complete."
}
