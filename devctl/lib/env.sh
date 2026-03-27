#!/usr/bin/env bash

set -e

ENV_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ENV_SCRIPT_DIR/utils.sh"
source "$ENV_SCRIPT_DIR/ui.sh"

devctl_env_project_root() {
	local project_dir="${1:-$PWD}"

	if [[ ! -d "$project_dir" ]]; then
		log_error "Project directory not found: $project_dir"
		return 1
	fi

	printf '%s' "$project_dir"
}

devctl_env_example_file() {
	printf '%s/.env.example' "$1"
}

devctl_env_output_file() {
	printf '%s/.env' "$1"
}

devctl_env_default_from_example() {
	local example_file="$1"
	local key="$2"
	local line value

	if [[ ! -f "$example_file" ]]; then
		return 0
	fi

	while IFS= read -r line; do
		case "$line" in
			${key}=*)
				value="${line#*=}"
				printf '%s' "$value"
				return 0
				;;
		esac
	done < "$example_file"
}

devctl_env_validate_db_url() {
	local value="$1"

	[[ "$value" =~ ^postgres(ql)?://[^[:space:]]+$ ]]
}

devctl_env_validate_secret_key() {
	local value="$1"

	[[ -n "$value" && "$value" != *[[:space:]]* ]]
}

devctl_env_prompt_value() {
	local prompt="$1"
	local default_value="$2"
	local validator="$3"
	local hide_input="${4:-false}"
	local show_default="${5:-true}"
	local value suffix

	if [[ -n "$default_value" && "$show_default" == "true" ]]; then
		suffix="[$default_value]"
	elif [[ -n "$default_value" ]]; then
		suffix="[default available]"
	else
		suffix=""
	fi

	if devctl_is_noninteractive; then
		if [[ -z "$default_value" ]]; then
			devctl_warning "Non-interactive mode requires a value for ${prompt}."
			return 1
		fi

		if "$validator" "$default_value"; then
			printf '%s' "$default_value"
			return 0
		fi

		devctl_warning "Default value for ${prompt} is invalid in non-interactive mode."
		return 1
	fi

	while true; do
		if [[ "$hide_input" == "true" ]]; then
			printf '%s %s: ' "$prompt" "$suffix" >&2
			read -r -s value
			printf '\n' >&2
		else
			printf '%s %s: ' "$prompt" "$suffix" >&2
			read -r value
		fi

		if [[ -z "$value" ]]; then
			value="$default_value"
		fi

		if [[ -z "$value" ]]; then
			devctl_warning "A value is required."
			continue
		fi

		if "$validator" "$value"; then
			printf '%s' "$value"
			return 0
		fi

		devctl_warning "Invalid value. Please try again."
	done
}

devctl_env_write_from_example() {
	local example_file="$1"
	local output_file="$2"
	local db_url="$3"
	local secret_key="$4"
	local tmp_file line key written_db_url="false" written_secret_key="false"

	tmp_file="$(mktemp)"
	trap 'rm -f "$tmp_file"' RETURN

	if [[ -f "$example_file" ]]; then
		while IFS= read -r line || [[ -n "$line" ]]; do
			case "$line" in
				''|\#*)
					printf '%s\n' "$line" >> "$tmp_file"
					;;
				*=*)
					key="${line%%=*}"
					case "$key" in
						DB_URL)
							printf 'DB_URL=%s\n' "$db_url" >> "$tmp_file"
							written_db_url="true"
							;;
						SECRET_KEY)
							printf 'SECRET_KEY=%s\n' "$secret_key" >> "$tmp_file"
							written_secret_key="true"
							;;
						*)
							printf '%s\n' "$line" >> "$tmp_file"
							;;
					esac
					;;
				*)
					printf '%s\n' "$line" >> "$tmp_file"
					;;
			esac
		done < "$example_file"
	fi

	if [[ "$written_db_url" != "true" ]]; then
		printf 'DB_URL=%s\n' "$db_url" >> "$tmp_file"
	fi

	if [[ "$written_secret_key" != "true" ]]; then
		printf 'SECRET_KEY=%s\n' "$secret_key" >> "$tmp_file"
	fi

	mv "$tmp_file" "$output_file"
	trap - RETURN
}

run_env_setup() {
	local project_dir example_file output_file db_url_default secret_default db_url secret_key

	devctl_log_init
	project_dir="$(devctl_env_project_root "${1:-$PWD}")"
	example_file="$(devctl_env_example_file "$project_dir")"
	output_file="$(devctl_env_output_file "$project_dir")"

	if [[ -f "$output_file" ]]; then
		if ! devctl_confirm ".env already exists at $output_file. Overwrite it?" N; then
			log_info "Skipped .env generation."
			return 0
		fi
	fi

	db_url_default="${DEVCTL_DB_URL:-${DEVCTL_DB_URL_DEFAULT:-$(devctl_env_default_from_example "$example_file" DB_URL)}}"
	secret_default="${DEVCTL_SECRET_KEY:-${DEVCTL_SECRET_KEY_DEFAULT:-$(devctl_env_default_from_example "$example_file" SECRET_KEY)}}"
	if [[ -z "$secret_default" ]]; then
		secret_default="$(devctl_generate_secret 32)"
	fi

	db_url="$(devctl_env_prompt_value 'DB URL' "$db_url_default" devctl_env_validate_db_url false true)"
	secret_key="$(devctl_env_prompt_value 'Secret key' "$secret_default" devctl_env_validate_secret_key true false)"

	if [[ ${#secret_key} -lt 16 ]]; then
		log_warn "Secret key is shorter than 16 characters."
	fi

	devctl_env_write_from_example "$example_file" "$output_file" "$db_url" "$secret_key"
	log_info "Generated .env at: $output_file"
	printf 'Created .env at %s\n' "$output_file"
}
