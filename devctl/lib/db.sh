#!/usr/bin/env bash

set -e

DB_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DB_SCRIPT_DIR/utils.sh"

devctl_db_require_apt() {
	if ! command -v apt-get >/dev/null 2>&1; then
		log_error "apt-get is required to install PostgreSQL."
		return 1
	fi
}

devctl_db_require_postgres_tools() {
	local tool

	for tool in psql createuser createdb; do
		if ! command -v "$tool" >/dev/null 2>&1; then
			log_error "Required PostgreSQL command not found: $tool"
			return 1
		fi
	done
}

devctl_db_run() {
	if command -v sudo >/dev/null 2>&1; then
		sudo -u postgres "$@"
	else
		"$@"
	fi
}

devctl_db_sql_literal() {
	local value="$1"
	value="${value//\\/\\\\}"
	value="${value//\'/\'\'}"
	printf "'%s'" "$value"
}

devctl_db_sql_identifier() {
	local value="$1"
	value="${value//\"/\"\"}"
	printf '"%s"' "$value"
}

devctl_db_install_postgres() {
	if command -v psql >/dev/null 2>&1 && command -v createdb >/dev/null 2>&1 && command -v createuser >/dev/null 2>&1; then
		log_info "PostgreSQL client tools are already installed."
		return 0
	fi

	log_info "Installing PostgreSQL packages."
	if [[ "$EUID" -ne 0 ]]; then
		if command -v sudo >/dev/null 2>&1; then
			sudo apt-get update
			sudo apt-get install -y postgresql postgresql-contrib
		else
			log_error "Root privileges or sudo are required to install PostgreSQL."
			return 1
		fi
	else
		apt-get update
		apt-get install -y postgresql postgresql-contrib
	fi
}

devctl_db_ensure_service_running() {
	if command -v systemctl >/dev/null 2>&1; then
		if systemctl is-active --quiet postgresql; then
			log_info "PostgreSQL service is already running."
			return 0
		fi

		log_info "Starting PostgreSQL service."
		if [[ "$EUID" -ne 0 ]] && command -v sudo >/dev/null 2>&1; then
			sudo systemctl start postgresql
		else
			systemctl start postgresql
		fi
		return 0
	fi

	if command -v service >/dev/null 2>&1; then
		log_info "Starting PostgreSQL service via service command."
		if [[ "$EUID" -ne 0 ]] && command -v sudo >/dev/null 2>&1; then
			sudo service postgresql start
		else
			service postgresql start
		fi
	fi
}

devctl_db_prompt_value() {
	local prompt="$1"
	local default_value="${2:-}"
	local value

	if devctl_is_noninteractive; then
		if [[ -z "$default_value" ]]; then
			log_error "Non-interactive mode requires a value for: $prompt"
			return 1
		fi

		printf '%s' "$default_value"
		return 0
	fi

	printf '%s: ' "$prompt" >&2
	read -r value
	printf '%s' "${value:-$default_value}"
}

devctl_db_prompt_secret() {
	local prompt="$1"
	local default_value="${2:-}"
	local secret

	if devctl_is_noninteractive; then
		if [[ -z "$default_value" ]]; then
			log_error "Non-interactive mode requires a value for: $prompt"
			return 1
		fi

		printf '%s' "$default_value"
		return 0
	fi

	printf '%s: ' "$prompt" >&2
	read -r -s secret
	printf '\n' >&2
	printf '%s' "${secret:-$default_value}"
}

devctl_db_role_exists() {
	local role_name="$1"

	devctl_db_run psql -tAc "SELECT 1 FROM pg_roles WHERE rolname = $(devctl_db_sql_literal "$role_name")" postgres 2>/dev/null | grep -q 1
}

devctl_db_database_exists() {
	local database_name="$1"

	devctl_db_run psql -tAc "SELECT 1 FROM pg_database WHERE datname = $(devctl_db_sql_literal "$database_name")" postgres 2>/dev/null | grep -q 1
}

devctl_db_create_role_if_needed() {
	local role_name="$1"
	local role_password="$2"

	if devctl_db_role_exists "$role_name"; then
		log_info "PostgreSQL role already exists: $role_name"
		devctl_db_run psql postgres -v ON_ERROR_STOP=1 -c "ALTER ROLE $(devctl_db_sql_identifier "$role_name") WITH LOGIN PASSWORD $(devctl_db_sql_literal "$role_password");"
		log_info "Updated password for role: $role_name"
		return 0
	fi

	log_info "Creating PostgreSQL role: $role_name"
	devctl_db_run createuser --createdb --login "$role_name"
	devctl_db_run psql postgres -v ON_ERROR_STOP=1 -c "ALTER ROLE $(devctl_db_sql_identifier "$role_name") WITH PASSWORD $(devctl_db_sql_literal "$role_password");"
	log_info "Password configured for role: $role_name"
}

devctl_db_create_database_if_needed() {
	local database_name="$1"
	local role_name="$2"

	if devctl_db_database_exists "$database_name"; then
		log_info "PostgreSQL database already exists: $database_name"
		return 0
	fi

	log_info "Creating PostgreSQL database: $database_name"
	devctl_db_run createdb --owner "$role_name" "$database_name"
}

devctl_db_output_connection_string() {
	local role_name="$1"
	local database_name="$2"
	local role_password="$3"

	printf 'Connection string: postgresql://%s:%s@localhost:5432/%s\n' "$role_name" "$role_password" "$database_name"
}

run_db_setup() {
	local database_default role_default role_password_default
	local database_name role_name role_password

	devctl_log_init
	devctl_db_require_apt
	devctl_db_install_postgres
	devctl_db_require_postgres_tools
	devctl_db_ensure_service_running

	database_default="${DEVCTL_DB_NAME:-${DEVCTL_DB_NAME_DEFAULT:-frappe}}"
	role_default="${DEVCTL_DB_USER:-${DEVCTL_DB_USER_DEFAULT:-frappe}}"
	role_password_default="${DEVCTL_DB_PASSWORD:-${DEVCTL_DB_PASSWORD_DEFAULT:-$(devctl_generate_secret 24)}}"

	database_name="$(devctl_db_prompt_value 'Database name' "$database_default")"
	role_name="$(devctl_db_prompt_value 'Database user' "$role_default")"

	while true; do
		role_password="$(devctl_db_prompt_secret 'Database password (hidden)' "$role_password_default")"
		if [[ -n "$role_password" ]]; then
			break
		fi
		log_warn "Password cannot be empty. Please try again."
	done

	devctl_db_create_role_if_needed "$role_name" "$role_password"
	devctl_db_create_database_if_needed "$database_name" "$role_name"
	devctl_db_output_connection_string "$role_name" "$database_name" "$role_password"
	log_info "Database setup complete."
}
