#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>

_validate_initialized() {
    local workspace=$1

    # Check if we are already in a HIKMA repository
    if [[ -d "${workspace}/.hikma" ]]; then
        log_message "Hikma repository is already initialized in this directory." "warn"
        return ${hikma_code__illegal_state}
    fi

    return 0
}

_create_dirs() {
    local workspace=$1

    local template="$(required_template "workspace" "cli")"   
    cp -r "${template}/." "${workspace}"

    local categories="$(required_config "hikma.categories")"
    categories=(${(s:,:)"${categories}"})

    # Create directories for each category
    for category in "${categories[@]}"; do
        # Trim any whitespace from category name
        category=$(echo "$category" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        
        # Create the directory
        mkdir -p "${workspace}/${category}"
        log_message "Created directory: $category" "INFO"
    done
}

_init_git() {
    local workspace=$1

    (
        cd "${workspace}"
        if [[ ! -d ".git" ]]; then
            git init
        fi

        git add .
        git commit -m "$(optional_config "hikma.commit_msg.workspace_init")"
    )
}


_set_hikma_workspace_env() {
    local workspace=$1
    
    local user_config_files=(
        "$HOME/.bashrc"
        "$HOME/.zshrc"
    )
    local var_name="hikma_workspace"
    local export_line="export ${var_name}=\"${workspace}\""
    local grep_pattern="export ${var_name}=" # Pattern to check for existing line


    # Update user configuration files
    for config_file in "${user_config_files[@]}"; do
        # Skip if file doesn't exist
        if [[ ! -f "$config_file" ]]; then
            continue
        fi

        # Check if any line defining hikma_workspace already exists
        # The grep_pattern is defined earlier as "export hikma_workspace="
        if ! grep -q -- "export ${var_name}=" "$config_file"; then
            echo "export ${var_name}=\"${workspace}\"" >> "$config_file"
        fi
    done

    return 0
}

# Check if the system has a valid Hikma workspace
# 
# Returns:
# - 0 if a valid workspace exists
# - 1 otherwise
# 
# Usage:
# hikma::workspace::exists || hadle_error
# hikma::workspace::exists && use_workspace
hikma::workspace::exists() {
    hikma::check::var "hikma_dir__workspace" &&
    hikma::check::file_exists "${hikma_dir__workspace}/${hikma_dir__config}"
}

# Check if teh given file/ directory is within workspace
#
# Parameters:
# - ${1}: path - Path to file/ directory to check
# 
# Returns:
# - 0 if current file/ directory is within workspace
# - 1 if outside workspace
# 
# Usage:
# hikma::check::in_workspace && return $?
# hikma::check::in_workspace || do_in_workspace
hikma::workspace::in_workspace() {
    hikma::workspace::exists || return $?

    local path="${1}"
    [[ $path == ${hikma_dir__workspace}* ]]
}


# Initialize the hikma_workspace directory structure at the current directory
# This function sets up the core directory structure and .hikma_config file
handle_workspace_init() {
    [[ -z "${hikma_workspace+x}" ]] && declare -gx hikma_workspace="$(pwd)"
    _validate_initialized "${hikma_workspace}"
    _create_dirs "${hikma_workspace}"
    _init_git "${hikma_workspace}"
    _set_hikma_workspace_env "${hikma_workspace}"
}

