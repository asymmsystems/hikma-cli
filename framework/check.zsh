#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>

# Common validation functions for Hikma.
#
# Naming convention:
# - fn_required   - Fatal if check fails
# - fn            - Non-fatal if check fails

# Create namespace for validation functions
typeset -A hikma
typeset -A hikma::check

# Get variable value by name (Zsh parameter expansion)
hikma::check::_get_var_value() {
    local var_name="${1}"
    echo "${(P)var_name}"
}

# Wrapper to enforce a check and log an error if it fails.
# Calls the given check function with the provided arguments.
# If the check fails (returns non-zero), it logs the given error message
# and returns `hikma_code__fatal`.
#
# Parameters:
# - ${1}: check_func      - The check function to call (e.g., hikma::check::dir)
# - ${2}: error_message   - The message to log if the check fails
# - ${@:3}: args...       - Arguments to pass to the check function
#
# Returns:
# - 0 if the check passes
# - hikma_code__fatal if the check fails
#
# Usage:
#   hikma::check::_require 
#       "hikma::check::dir" \
#       "Required directory does not exist: ${hikma_dir__workspace}" \
#       "${hikma_dir__workspace}"
hikma::check::_require() {
    local func_name="${1}"
    local message="${2}"
    
    shift 2
    if ! "${func_name}" "$@"; then
        log_message "${message}" "error"
        return "${hikma_code__fatal}"
    fi

    return 0
}

# Check if a variable is set and non-empty (non-fatal if not)
# 
# Parameters:
# - ${1}: var_name - Name of the variable to check
# 
# Returns:
# - 0 if variable is set and non-empty
# - 1 if not set or empty
# 
# Usage:
# hikma::check::var "var" || handle_error
# hikma::check::var "var" || use_var
hikma::check::var() {
    local var_name="${1}"
    local value=$(hikma::check::_get_var_value "${var_name}")
    
    [[ -n "$value" ]]
}

# Check if a variable is set and non-empty (fatal if not)
# 
# Parameters:
# - ${1}: var_name - Name of the variable to check
# 
# Returns:
# - 0 if variable is set and non-empty
# - hikma_code__fatal if not set or empty
# 
# Usage:
# hikma::check::var_required "var"
hikma::check::var_required() {
    hikma::check::_require \
        "hikma::check::var" \
        "Required variable is not set: $*" \
        "$@"
}

# Check if multiple variables are set (non-fatal if not)
# 
# Parameters:
# - $@: var_names - Names of variables to check
# 
# Returns:
# - 0 if all variables are set and non-empty
# - 1 if any are not set or empty
# 
# Usage:
# hikma::check::vars_optional var1 var2 var3 || handle_error
# hikma::check::vars_optional var1 var2 var3 && do_if_all_defined
hikma::check::vars() {
    local errors=()
    local var_name
    
    for var_name in "$@"; do
        if ! hikma::check::var "${var_name}"; then
            errors+=("${var_name}")
        fi
    done
    
    if (( ${#errors[@]} > 0 )); then
        return 1
    fi
    
    return 0
}

# Check if multiple variables are set (fatal if not)
# 
# Parameters:
# - $@: var_names - Names of variables to check
# 
# Returns:
# - 0 if all variables are set and non-empty
# - hikma_code__wrong_input if any are not set or empty
# 
# Usage:
# hikma::check::vars_required var1 var2 var3
hikma::check::vars_required() {
    hikma::check::_require \
        "hikma::check::vars" \
        "Required variable(s) are not set: $*" \
        "$@"
}

# Check if a directory exists
# 
# Parameters:
# - ${1}: dir_path - Path to directory to check
# 
# Returns:
# - 0 if directory exists
# - 1 if not exists
# 
# Usage:
# hikma::check::dir "/path/to/dir" || handle_error
# hikma::check::dir "/path/to/dir" && use_dir
hikma::check::dir() {
    local dir_path="${1}"
    [[ -d "$dir_path" ]]
}

# Check if a directory exists (fatal if not)
# 
# Parameters:
# - ${1}: dir_path - Path to directory to check
# 
# Returns:
# - 0 if directory exists
# - hikma_code__fatal if not exists
# 
# Usage:
# hikma::check::dir_required "${hikma_dir__workspace}"
hikma::check::dir_required() {
    hikma::check::_require \
        "hikma::check::dir" \
        "Required directory does not exist: $*" \
        "$@"
}

# Check if a file exists
# 
# Parameters:
# - ${1}: file_path - Path to file to check
# 
# Returns:
# - 0 if file exists
# - 1 if not exists
# 
# Usage:
# hikma::check::file "/path/to/file" || handle_error
# hikma::check::file "/path/to/file" && use_file
hikma::check::file() {
    local file_path="${1}"
    [[ -f "$file_path" ]]
}

# Check if a file exists (fatal if not)
# 
# Parameters:
# - ${1}: file_path - Path to file to check
# 
# Returns:
# - 0 if file exists
# - hikma_code__fatal if not exists
# 
# Usage:
# hikma::check::file_required "/path/to/file"
hikma::check::file_required() {
    hikma::check::_require \
        "hikma::check::file" \
        "Required file does not exist: $*" \
        "$@"
}

# Check if file is readable
# 
# Parameters:
# - ${1}: file_path - Path to file to check
# 
# Returns:
# - 0 if file is readable
# - 1 if not readable
# 
# Usage:
# hikma::check::file_readable "/path/to/file" || alternate_file
# hikma::check::file_readable "/path/to/file" && read_file
hikma::check::file_readable() {
    local file_path="${1}"
    [[ -r "$file_path" ]]
}

# Check if file is readable (fatal if not)
# 
# Parameters:
# - ${1}: file_path - Path to file to check
# 
# Returns:
# - 0 if file is readable
# - hikma_code__fatal if not readable
# 
# Usage:
# hikma::check::file_readable_required
hikma::check::file_readable_required() {
    hikma::check::_require \
        "hikma::check::file_readable" \
        "File not readable: $*" \
        "$@"
}

# Check if directory is writable
# 
# Parameters:
# - ${1}: dir_path - Path to directory to check
# 
# Returns:
# - 0 if directory is writable
# - 1 if not writable
# 
# Usage:
# hikma::check::dir_writable "/path/to/dir" || alternate_dir
# hikma::check::dir_writable "/path/to/dir" && write_in_dir
hikma::check::dir_writable() {
    local dir_path="${1}"
    [[ -w "$dir_path" ]]
}

# Check if directory is writable (fatal if not)
# 
# Parameters:
# - ${1}: dir_path - Path to directory to check
# 
# Returns:
# - 0 if directory is writable
# - hikma_code__fatal if not writable
# 
# Usage:
# hikma::check::dir_writable_required "/path/to/dir" 
hikma::check::dir_writable_required() {
    hikma::check::_require \
        "hikma::check::dir_writable" \
        "Directory not writable: $*" \
        "$@"
}



















## IF REQUIRED BELOW



# ============================================================================
# Input Validation Functions
# ============================================================================

# Check if string is not empty
# 
# Parameters:
# - ${1}: value - String to check
# - ${2}: field_name - Name of field for error message (optional, default: "value")
# 
# Returns:
# - 0 if not empty
# - hikma_code__wrong_input if empty
# 
# Usage:
# hikma::check::not_empty "$user_input" "username" || return $?
hikma::check::not_empty() {
    local value="${1}"
    local field_name="${2:-value}"
    
    if [[ -z "$value" ]]; then
        log_message "${field_name} cannot be empty" "error"
        return ${hikma_code__wrong_input}
    fi
    return 0
}

# Check if string matches pattern
# 
# Parameters:
# - ${1}: value - String to check
# - ${2}: pattern - Regular expression pattern
# - ${3}: field_name - Name of field for error message (optional, default: "value")
# 
# Returns:
# - 0 if matches pattern
# - hikma_code__wrong_input if doesn't match
# 
# Usage:
# hikma::check::matches_pattern "$email" '^[^@]+@[^@]+\.[^@]+$' "email" || return $?
hikma::check::matches_pattern() {
    local value="${1}"
    local pattern="${2}"
    local field_name="${3:-value}"
    
    if [[ ! "$value" =~ $pattern ]]; then
        log_message "${field_name} '$value' does not match required pattern" "error"
        return ${hikma_code__wrong_input}
    fi
    return 0
}

# Check if name is valid for filesystem
# 
# Parameters:
# - ${1}: name - Name to validate
# 
# Returns:
# - 0 if valid filesystem name
# - hikma_code__wrong_input if invalid
# 
# Usage:
# hikma::check::valid_filename "$hikma_id__project" || return $?
hikma::check::valid_filename() {
    local name="${1}"
    
    # Check for empty
    hikma::check::not_empty "$name" "filename" || return $?
    
    # Check for invalid characters
    if [[ "$name" =~ '[/\\:*?"<>|]' ]]; then
        log_message "Filename contains invalid characters: $name" "error"
        return ${hikma_code__wrong_input}
    fi
    
    # Check for reserved names
    local reserved_names=(".." "." ".git" ".hikma_config" ".hikma_audit")
    if is_in_array "$name" "${reserved_names[@]}"; then
        log_message "Filename is reserved: $name" "error"
        return ${hikma_code__wrong_input}
    fi
    
    return 0
}

# Check if path is safe (no path traversal)
# 
# Parameters:
# - ${1}: path - Path to validate
# - ${2}: path_type - Expected path type: "relative" or "absolute" (optional, default: "relative")
# 
# Returns:
# - 0 if path is safe
# - hikma_code__wrong_input if unsafe
# 
# Usage:
# hikma::check::safe_path "$user_path" || return $?
hikma::check::safe_path() {
    local path="${1}"
    local path_type="${2:-relative}"
    
    # Check for path traversal attempts
    if [[ "$path" =~ \.\. ]]; then
        log_message "Path traversal detected in: $path" "error"
        return ${hikma_code__wrong_input}
    fi
    
    # Check for absolute paths when expecting relative
    if [[ "$path" =~ ^/ ]] && [[ "$path_type" == "relative" ]]; then
        log_message "Absolute path not allowed: $path" "error"
        return ${hikma_code__wrong_input}
    fi
    
    return 0
}

# Check if value is numeric
# 
# Parameters:
# - ${1}: value - Value to check
# - ${2}: field_name - Name of field for error message (optional, default: "value")
# 
# Returns:
# - 0 if numeric
# - hikma_code__wrong_input if not numeric
# 
# Usage:
# hikma::check::is_numeric "$count" "item count" || return $?
hikma::check::is_numeric() {
    local value="${1}"
    local field_name="${2:-value}"
    
    if [[ ! "$value" =~ ^[0-9]+$ ]]; then
        log_message "${field_name} must be numeric: $value" "error"
        return ${hikma_code__wrong_input}
    fi
    return 0
}

# Check if value is in array
# 
# Parameters:
# - ${1}: value - Value to check
# - $@: array elements - Rest of arguments form the valid values array
# 
# Returns:
# - 0 if value is in array
# - hikma_code__wrong_input if not in array
# 
# Usage:
# hikma::check::in_array "$choice" "option1" "option2" "option3" || return $?
hikma::check::in_array() {
    local value="${1}"
    shift
    local array=("$@")
    
    if ! is_in_array "$value" "${array[@]}"; then
        log_message "Invalid value '$value'. Valid options: ${array[*]}" "error"
        return ${hikma_code__wrong_input}
    fi
    return 0
}

# ============================================================================
# System Validation Functions
# ============================================================================

# Check if command exists
# 
# Parameters:
# - ${1}: cmd - Command name to check
# 
# Returns:
# - 0 if command exists
# - hikma_code__fatal if command not found
# 
# Usage:
# hikma::check::command_exists "git" || return $?
hikma::check::command_exists() {
    local cmd="${1}"
    
    if ! command -v "$cmd" &>/dev/null; then
        log_message "Required command not found: $cmd" "error"
        return ${hikma_code__fatal}
    fi
    return 0
}

# Check if Git repository is valid
# 
# Parameters:
# - ${1}: repo_path - Path to repository (optional, default: current directory)
# 
# Returns:
# - 0 if valid git repository
# - hikma_code__illegal_state if not a git repo or invalid
# 
# Usage:
# hikma::check::git_repo || return $?
# hikma::check::git_repo "/path/to/repo" || return $?
hikma::check::git_repo() {
    local repo_path="${1:-.}"
    
    if ! hikma::check::dir_exists "${repo_path}/.git"; then
        log_message "Not a Git repository: $repo_path" "error"
        return ${hikma_code__illegal_state}
    fi
    
    # Check if git is available
    hikma::check::command_exists "git" || return $?
    
    # Check if it's a valid git repo
    (cd "$repo_path" && git rev-parse --git-dir &>/dev/null) || {
        log_message "Invalid Git repository: $repo_path" "error"
        return ${hikma_code__illegal_state}
    }
    
    return 0
}

# ============================================================================
# Configuration Validation Functions
# ============================================================================

# Check if function exists
# 
# Parameters:
# - ${1}: func_name - Function name to check
# 
# Returns:
# - 0 if function exists
# - hikma_code__illegal_state if function not found
# 
# Usage:
# hikma::check::function_exists "gen_email_name" || return $?
hikma::check::function_exists() {
    local func_name="${1}"
    
    if ! (( $+functions[$func_name] )); then
        log_message "Function not found: $func_name" "error"
        return ${hikma_code__illegal_state}
    fi
    return 0
}

# Check if template file is valid
# 
# Parameters:
# - ${1}: template_path - Path to template file
# 
# Returns:
# - 0 if valid template file
# - Inherits errors from file checks
# 
# Usage:
# hikma::check::valid_template "/path/to/template.org" || return $?
hikma::check::valid_template() {
    local template_path="${1}"
    
    # Check file exists and is readable
    hikma::check::file_exists "$template_path" || {
        log_message "Template file does not exist: $template_path" "error"
        return ${hikma_code__wrong_input}
    }
    
    hikma::check::file_readable "$template_path" || return $?
    
    # Could add more template-specific validation here
    # e.g., check for required placeholders, valid org-mode syntax, etc.
    
    return 0
}

# ============================================================================
# Date/Time Validation Functions
# ============================================================================

# Check if date format is valid
# 
# Parameters:
# - ${1}: date_str - Date string to validate
# - ${2}: format - Expected date format (optional, default: "%Y-%m-%d")
# 
# Returns:
# - 0 if valid date format
# - hikma_code__wrong_input if invalid format
# 
# Usage:
# hikma::check::valid_date "2023-05-20" || return $?
# hikma::check::valid_date "05/20/2023" "%m/%d/%Y" || return $?
hikma::check::valid_date() {
    local date_str="${1}"
    local format="${2:-%Y-%m-%d}"
    
    # Try to parse the date (platform-specific)
    local date_cmd="date"
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # macOS
        if ! $date_cmd -j -f "$format" "$date_str" &>/dev/null 2>&1; then
            log_message "Invalid date format: $date_str (expected $format)" "error"
            return ${hikma_code__wrong_input}
        fi
    else
        # Linux
        if ! $date_cmd -d "$date_str" "+$format" &>/dev/null 2>&1; then
            log_message "Invalid date format: $date_str (expected $format)" "error"
            return ${hikma_code__wrong_input}
        fi
    fi
    return 0
}

# ============================================================================
# Compound Validation Functions
# ============================================================================

# Compound validation for concern operations
# 
# Parameters:
# - ${1}: category - Category name
# - ${2}: concern - Concern name
# - ${3}: operation - Operation type: "create", "delete", "archive", "move" (optional, default: "create")
# 
# Returns:
# - 0 if validation passes
# - Various error codes depending on validation failure
# 
# Usage:
# hikma::check::concern_valid "projects" "my-project" "create" || return $?
hikma::check::concern_valid() {
    local category="${1}"
    local concern="${2}"
    local operation="${3:-create}"
    
    # Validate workspace
    hikma::check::in_workspace || return $?
    
    # Validate category
    validate_category "$category" || return $?
    
    # Validate concern name
    hikma::check::valid_filename "$concern" || return $?
    
    # Operation-specific validation
    case "$operation" in
        create)
            # Check concern doesn't already exist
            if is_concern_exists "$category" "$concern"; then
                log_message "Concern '$concern' already exists in '$category'" "error"
                return ${hikma_code__illegal_state}
            fi
            ;;
        delete|archive|move)
            # Check concern exists
            if ! is_concern_exists "$category" "$concern"; then
                log_message "Concern '$concern' not found in '$category'" "error"
                return ${hikma_code__illegal_state}
            fi
            ;;
        *)
            log_message "Invalid operation: $operation" "error"
            return ${hikma_code__wrong_input}
            ;;
    esac
    
    return 0
}

# ============================================================================
# Backward Compatibility Aliases (Deprecated)
# ============================================================================

# These are provided for backward compatibility but should be replaced
# with the namespaced versions in new code

validate_var_set() {
    log_message "validate_var_set is deprecated, use hikma::check::var_required" "warn"
    hikma::check::var_required "$@"
}

required_var() {
    log_message "required_var is deprecated, use hikma::check::var_required" "warn"
    hikma::check::var_required "$@"
}

optional_var() {
    log_message "optional_var is deprecated, use hikma::check::var_optional" "warn"
    hikma::check::var_optional "$@"
}

required_file() {
    log_message "required_file is deprecated, use hikma::check::file_required" "warn"
    hikma::check::file_required "$@"
}

optional_file() {
    log_message "optional_file is deprecated, use hikma::check::file_optional" "warn"
    hikma::check::file_optional "$@"
}

required_dir() {
    log_message "required_dir is deprecated, use hikma::check::dir_required" "warn"
    hikma::check::dir_required "$@"
}

optional_dir() {
    log_message "optional_dir is deprecated, use hikma::check::dir_optional" "warn"
    hikma::check::dir_optional "$@"
}

# Export validation status for debugging
export HIKMA_VALIDATION_LOADED=1
