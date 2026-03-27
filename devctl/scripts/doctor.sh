#!/usr/bin/env bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

print_banner() {
	printf '========================================\n'
	printf '            Environment Doctor          \n'
	printf '========================================\n'
}

print_status() {
	local label="$1"
	local status="$2"
	local detail="$3"

	printf '%-10s %-7s %s\n' "$label" "$status" "$detail"
}

check_command() {
	local label="$1"
	local command_name="$2"
	local fix_hint="$3"

	if command -v "$command_name" >/dev/null 2>&1; then
		print_status "$label" "OK" "($("$command_name" --version 2>/dev/null | head -n 1 || printf '%s' "$command_name"))"
	else
		print_status "$label" "Missing" ""
		printf '  Fix: %s\n' "$fix_hint"
	fi
}

check_python() {
	if command -v python3 >/dev/null 2>&1; then
		print_status "python" "OK" "($(python3 --version 2>&1))"
	else
		print_status "python" "Missing" ""
		printf '  Fix: Install Python 3, for example: sudo apt-get install -y python3 python3-venv\n'
	fi
}

check_postgres() {
	local has_psql="false"
	local has_postgres="false"
	local detail=""

	if command -v psql >/dev/null 2>&1; then
		has_psql="true"
		detail="psql"
	fi

	if command -v postgres >/dev/null 2>&1; then
		has_postgres="true"
		if [[ -n "$detail" ]]; then
			detail="$detail, postgres"
		else
			detail="postgres"
		fi
	fi

	if [[ "$has_psql" == "true" || "$has_postgres" == "true" ]]; then
		print_status "postgres" "OK" "($detail)"
	else
		print_status "postgres" "Missing" ""
		printf '  Fix: Install PostgreSQL client/server tools, for example: sudo apt-get install -y postgresql postgresql-client\n'
	fi
}

main() {
	print_banner
	printf 'Checking tools...\n\n'

	check_command "git" git "Install Git, for example: sudo apt-get install -y git"
	check_python
	check_command "node" node "Install Node.js, for example: sudo apt-get install -y nodejs npm"
	check_command "docker" docker "Install Docker, for example: sudo apt-get install -y docker.io docker-compose-plugin"
	check_postgres

	printf '\nDone.\n'
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	main
fi
