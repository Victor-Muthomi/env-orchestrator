#!/usr/bin/env bash

devctl_clear_screen() {
	clear >/dev/null 2>&1 || printf '\033[H\033[J'
}

devctl_print_header() {
	devctl_section_header 'devctl'
}

devctl_print_menu() {
	printf '1. Full Setup\n'
	printf '2. System Setup\n'
	printf '3. Project Setup\n'
	printf '4. Docker Setup\n'
	printf '5. Exit\n\n'
}

devctl_prompt_choice() {
	local configured_choice

	if configured_choice="$(devctl_value_from_env_vars DEVCTL_SETUP_CHOICE)"; then
		printf '%s' "$configured_choice"
		return 0
	fi

	if devctl_is_noninteractive; then
		printf '1'
		return 0
	fi

	printf 'Select an option [1-5]: ' >&2
	read -r choice
	printf '%s' "$choice"
}

devctl_ui_supports_color() {
	[[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-}" != "dumb" ]]
}

devctl_ui_color() {
	local code="$1"
	shift

	if devctl_ui_supports_color; then
		printf '\033[%sm%s\033[0m' "$code" "$*"
	else
		printf '%s' "$*"
	fi
}

devctl_info() {
	printf '%s\n' "$(devctl_ui_color '36' 'INFO:') $*"
}

devctl_success() {
	printf '%s\n' "$(devctl_ui_color '32' 'SUCCESS:') $*"
}

devctl_warning() {
	printf '%s\n' "$(devctl_ui_color '33' 'WARNING:') $*"
}

devctl_error() {
	printf '%s\n' "$(devctl_ui_color '31' 'ERROR:') $*" >&2
}

devctl_confirm() {
	local prompt="${1:-Are you sure?}"
	local default_answer="${2:-N}"
	local suffix="[y/N]"
	local reply

	case "$default_answer" in
		Y|y)
			suffix="[Y/n]"
			;;
		N|n)
			suffix="[y/N]"
			;;
		*)
			default_answer="N"
			;;
	esac

	if devctl_is_noninteractive; then
		if devctl_assume_yes; then
			log_info "Auto-confirmed yes: $prompt"
			return 0
		fi

		case "$default_answer" in
			Y|y)
				log_info "Auto-selected default yes: $prompt"
				return 0
				;;
			*)
				log_info "Auto-selected default no: $prompt"
				return 1
				;;
		esac
	fi

	while true; do
		printf '%s %s ' "$prompt" "$suffix" >&2
		read -r reply
		if [[ -z "$reply" ]]; then
			reply="$default_answer"
		fi

		case "$reply" in
			Y|y|yes|YES)
				return 0
				;;
			N|n|no|NO)
				return 1
				;;
			*)
				devctl_warning "Please answer yes or no."
				;;
		esac
	done
}

devctl_spinner() {
	local message="$1"
	shift

	if ! [[ -t 1 && -t 2 ]]; then
		"$@"
		return $?
	fi

	local spin_chars='|/-\\'
	local index=0
	local status=0
	local pid

	printf '%s ' "$message"
	"$@" &
	pid=$!

	while kill -0 "$pid" 2>/dev/null; do
		printf '\r%s %s' "$message" "${spin_chars:index%4:1}"
		index=$((index + 1))
		sleep 0.1
	done

	wait "$pid"
	status=$?

	if [[ $status -eq 0 ]]; then
		printf '\r%s %s\n' "$message" "$(devctl_ui_color '32' 'done')"
	else
		printf '\r%s %s\n' "$message" "$(devctl_ui_color '31' 'failed')"
	fi

	return "$status"
}

devctl_section_header() {
	local title="$1"
	local width="${2:-40}"
	local line

	line=$(printf '%*s' "$width" '' | tr ' ' '=')
	printf '%s\n' "$line"
	printf '%s\n' "$title"
	printf '%s\n\n' "$line"
}
