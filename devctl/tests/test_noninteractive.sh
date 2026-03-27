#!/usr/bin/env bash

set -euo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEVCTL_DIR="$(cd "$TEST_DIR/.." && pwd)"

source "$DEVCTL_DIR/lib/utils.sh"
source "$DEVCTL_DIR/lib/ui.sh"
source "$DEVCTL_DIR/lib/db.sh"
source "$DEVCTL_DIR/lib/env.sh"
source "$DEVCTL_DIR/lib/project.sh"
source "$DEVCTL_DIR/lib/workspace.sh"
source "$DEVCTL_DIR/lib/git.sh"

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

assert_equals() {
	local expected="$1"
	local actual="$2"
	local message="$3"

	if [[ "$expected" != "$actual" ]]; then
		fail "$message (expected '$expected', got '$actual')"
	fi
}

assert_success() {
	local message="$1"
	shift

	if ! "$@"; then
		fail "$message"
	fi
}

assert_failure() {
	local message="$1"
	shift

	if "$@"; then
		fail "$message"
	fi
}

reset_devctl_state() {
	unset DEVCTL_NONINTERACTIVE DEVCTL_ASSUME_YES DEVCTL_CONFIG_FILE DEVCTL_SETUP_CHOICE
	unset DEVCTL_GIT_NAME DEVCTL_GIT_EMAIL DEVCTL_WORKSPACE_DIR DEVCTL_WORKSPACE_DIRS
	unset DEVCTL_PROJECT_DIR DEVCTL_PROJECT_TYPE DEVCTL_DB_NAME DEVCTL_DB_NAME_DEFAULT
	unset DEVCTL_DB_USER DEVCTL_DB_USER_DEFAULT DEVCTL_DB_PASSWORD DEVCTL_DB_PASSWORD_DEFAULT
	unset DEVCTL_DB_URL DEVCTL_DB_URL_DEFAULT DEVCTL_SECRET_KEY DEVCTL_SECRET_KEY_DEFAULT
	DEVCTL_NONINTERACTIVE=false
	DEVCTL_ASSUME_YES=false
	DEVCTL_CONFIG_FILE=""
	DEVCTL_REMAINING_ARGS=()
}

test_parse_global_flags() {
	reset_devctl_state
	devctl_parse_global_flags setup --auto --config /tmp/devctl.conf extra
	assert_equals "true" "$DEVCTL_NONINTERACTIVE" "auto mode should enable non-interactive mode"
	assert_equals "false" "$DEVCTL_ASSUME_YES" "auto mode should not force yes"
	assert_equals "/tmp/devctl.conf" "$DEVCTL_CONFIG_FILE" "config file should be captured"
	assert_equals "setup" "${DEVCTL_REMAINING_ARGS[0]}" "command should remain available"
	assert_equals "extra" "${DEVCTL_REMAINING_ARGS[1]}" "positional args should remain available"
}

test_confirm_modes() {
	reset_devctl_state
	devctl_enable_auto_mode
	assert_success "auto mode should accept default yes confirmations" devctl_confirm "Continue?" Y
	assert_failure "auto mode should reject default no confirmations" devctl_confirm "Continue?" N

	reset_devctl_state
	devctl_enable_yes_mode
	assert_success "yes mode should force yes confirmations" devctl_confirm "Continue?" N
}

test_noninteractive_prompt_defaults() {
	reset_devctl_state
	devctl_enable_auto_mode
	assert_equals "1" "$(devctl_prompt_choice)" "menu choice should default to full setup"
	assert_equals "/tmp/workspace" "$(devctl_workspace_prompt_path /tmp/workspace)" "workspace path should use the default"
	assert_equals "backend,frontend,tools" "$(devctl_workspace_prompt_custom_dirs)" "workspace dirs should use defaults"
	assert_equals "/tmp/project" "$(devctl_project_prompt_dir /tmp/project)" "project dir should use the provided default"
	assert_equals "1" "$(devctl_project_prompt_type)" "project type should default to Flask"
	assert_equals "frappe" "$(devctl_db_prompt_value 'Database name' 'frappe')" "db prompt should use default value"
	assert_equals "secret-pass" "$(devctl_db_prompt_secret 'Database password' 'secret-pass')" "db secret prompt should use default value"
	assert_equals "postgresql://user:pass@localhost:5432/app" "$(devctl_env_prompt_value 'DB URL' 'postgresql://user:pass@localhost:5432/app' devctl_env_validate_db_url false true)" "env prompt should use default DB URL"
}

test_configured_prompt_overrides() {
	reset_devctl_state
	devctl_enable_auto_mode
	export DEVCTL_SETUP_CHOICE=4
	export DEVCTL_WORKSPACE_DIR=/srv/workspace
	export DEVCTL_WORKSPACE_DIRS=api,web
	export DEVCTL_PROJECT_DIR=/srv/project
	export DEVCTL_PROJECT_TYPE=fullstack
	assert_equals "4" "$(devctl_prompt_choice)" "menu choice should honor config"
	assert_equals "/srv/workspace" "$(devctl_workspace_prompt_path /tmp/workspace)" "workspace path should honor config"
	assert_equals "api,web" "$(devctl_workspace_prompt_custom_dirs)" "workspace dirs should honor config"
	assert_equals "/srv/project" "$(devctl_project_prompt_dir /tmp/project)" "project dir should honor config"
	assert_equals "fullstack" "$(devctl_project_prompt_type)" "project type should honor config"
}

test_git_identity_noninteractive() {
	reset_devctl_state
	devctl_enable_auto_mode
	export DEVCTL_GIT_NAME="CI Bot"
	export DEVCTL_GIT_EMAIL="ci@example.com"
	assert_success "git identity should resolve from config in non-interactive mode" devctl_prompt_git_identity
	assert_equals "CI Bot" "$DEVCTL_GIT_NAME" "git name should be preserved"
	assert_equals "ci@example.com" "$DEVCTL_GIT_EMAIL" "git email should be preserved"
}

test_pause_skips_noninteractive() {
	reset_devctl_state
	devctl_enable_auto_mode
	assert_success "pause should not block in non-interactive mode" devctl_pause
	assert_success "pause-after-task should not block in non-interactive mode" devctl_pause_after_task "Task"
}

main() {
	test_parse_global_flags
	test_confirm_modes
	test_noninteractive_prompt_defaults
	test_configured_prompt_overrides
	test_git_identity_noninteractive
	test_pause_skips_noninteractive
	printf 'PASS: test_noninteractive.sh\n'
}

main "$@"
