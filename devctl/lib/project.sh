#!/usr/bin/env bash

set -e

PROJECT_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT_DIR="$(cd "$PROJECT_SCRIPT_DIR/.." && pwd)"
PROJECT_TEMPLATES_DIR="$PROJECT_ROOT_DIR/templates"
source "$PROJECT_SCRIPT_DIR/utils.sh"
source "$PROJECT_SCRIPT_DIR/ui.sh"
source "$PROJECT_SCRIPT_DIR/python.sh"
source "$PROJECT_SCRIPT_DIR/node.sh"

devctl_project_expand_path() {
	local input_path="${1:-}"

	case "$input_path" in
		~)
			printf '%s' "$HOME"
			;;
		~/*)
			printf '%s/%s' "$HOME" "${input_path#~/}"
			;;
		*)
			printf '%s' "$input_path"
			;;
	esac
}

devctl_project_resolve_dir() {
	local project_dir="${1:-$PWD}"
	local resolved_dir

	resolved_dir="$(devctl_project_expand_path "$project_dir")"
	if [[ ! -d "$resolved_dir" ]]; then
		log_error "Project directory does not exist: $resolved_dir"
		return 1
	fi

	printf '%s' "$resolved_dir"
}

devctl_project_prompt_dir() {
	local default_dir="${1:-$PWD}"
	local project_dir

	if project_dir="$(devctl_value_from_env_vars DEVCTL_PROJECT_DIR)"; then
		printf '%s' "$project_dir"
		return 0
	fi

	if devctl_is_noninteractive; then
		printf '%s' "$default_dir"
		return 0
	fi

	printf 'Project directory [%s]: ' "$default_dir" >&2
	read -r project_dir
	printf '%s' "${project_dir:-$default_dir}"
}

devctl_project_prompt_type() {
	local choice

	if choice="$(devctl_value_from_env_vars DEVCTL_PROJECT_TYPE)"; then
		printf '%s' "$choice"
		return 0
	fi

	if devctl_is_noninteractive; then
		printf '1'
		return 0
	fi

	devctl_section_header "Project Type"
	printf '1. Flask\n'
	printf '2. FastAPI\n'
	printf '3. Node API\n'
	printf '4. Fullstack\n\n'
	printf 'Select a project type [1-4]: ' >&2
	read -r choice
	printf '%s' "$choice"
}

devctl_project_template_name() {
	case "$1" in
		1|flask|Flask)
			printf 'flask'
			;;
		2|fastapi|FastAPI)
			printf 'fastapi'
			;;
		3|node-api|node|Node\ API|NodeAPI)
			printf 'node-api'
			;;
		4|fullstack|Fullstack)
			printf 'fullstack'
			;;
		*)
			return 1
			;;
	esac
}

devctl_project_template_dir() {
	local template_name="$1"
	printf '%s/%s' "$PROJECT_TEMPLATES_DIR" "$template_name"
}

devctl_project_copy_tree() {
	local source_dir="$1"
	local target_dir="$2"
	local copied_any="false"
	local item item_name

	if [[ ! -d "$source_dir" ]]; then
		log_warn "Template directory not found: $source_dir"
		return 0
	fi

	shopt -s dotglob nullglob
	for item in "$source_dir"/*; do
		item_name="${item##*/}"
		if [[ -e "$target_dir/$item_name" ]]; then
			log_info "Skipping existing path: $target_dir/$item_name"
			continue
		fi

		cp -a "$item" "$target_dir/"
		copied_any="true"
		log_info "Copied template item: $item_name"
	done
	shopt -u dotglob nullglob

	if [[ "$copied_any" != "true" ]]; then
		log_info "No new template files were copied."
	fi
}

devctl_project_setup_python() {
	local project_dir="$1"

	if [[ -f "$project_dir/requirements.txt" || -f "$project_dir/pyproject.toml" ]]; then
		run_python_setup "$project_dir"
	else
		log_info "Python dependencies not detected for: $project_dir"
	fi
}

devctl_project_setup_node() {
	local project_dir="$1"

	if [[ -f "$project_dir/package.json" ]]; then
		if devctl_confirm "Install Node dependencies in $project_dir?" Y; then
			(
				cd "$project_dir"
				setup_node "${DEVCTL_INSTALL_YARN:-false}"
				if command -v npm >/dev/null 2>&1; then
					log_info "Installing Node dependencies with npm."
					npm install
				fi
			)
		else
			log_info "Skipped Node dependency installation."
		fi
	else
		log_info "Node package.json not detected for: $project_dir"
	fi
}

devctl_project_run_migrations_if_applicable() {
	local project_dir="$1"

	if [[ -f "$project_dir/alembic.ini" && -d "$project_dir/migrations" ]]; then
		log_info "Running Alembic migrations."
		(
			cd "$project_dir"
			if [[ -x "$project_dir/.venv/bin/alembic" ]]; then
				"$project_dir/.venv/bin/alembic" upgrade head
			elif command -v alembic >/dev/null 2>&1; then
				alembic upgrade head
			else
				log_warn "Alembic is not available; skipping migrations."
			fi
		)
		return 0
	fi

	log_info "No migrations detected for: $project_dir"
}

run_project_setup() {
	local project_input project_dir template_choice template_name template_dir

	devctl_log_init
	project_input="$(devctl_project_prompt_dir "${1:-$PWD}")"
	project_dir="$(devctl_project_resolve_dir "$project_input")"
	template_choice="$(devctl_project_prompt_type)"
	template_name="$(devctl_project_template_name "$template_choice")" || {
		log_error "Invalid project type selection."
		return 1
	}
	template_dir="$(devctl_project_template_dir "$template_name")"

	devctl_section_header "Project Setup"
	log_info "Project directory: $project_dir"
	log_info "Template selected: $template_name"

	if [[ -d "$template_dir" ]]; then
		devctl_project_copy_tree "$template_dir" "$project_dir"
	else
		log_warn "Template path is missing: $template_dir"
	fi

	case "$template_name" in
		flask|fastapi)
			devctl_project_setup_python "$project_dir"
			devctl_project_run_migrations_if_applicable "$project_dir"
			;;
		node-api)
			devctl_project_setup_node "$project_dir"
			;;
		fullstack)
			devctl_project_setup_python "$project_dir"
			devctl_project_setup_node "$project_dir"
			devctl_project_run_migrations_if_applicable "$project_dir"
			;;
	esac

	log_info "Project initialization complete for: $project_dir"
	printf 'Project ready at %s\n' "$project_dir"
}
