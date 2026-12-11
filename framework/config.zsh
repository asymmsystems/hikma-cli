#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>

# Hikma Hierarchical Configuration Framework
#
# Provides a two-layered system for managing Hikma configurations and files
# across a hierarchical workspace structure with `.hikma` directories.
#
# Filesystem-based config resolution
# - Searches for files within `.hikma` directories in a defined hierarchy
# - Supports override directory via --hikma.dir.config
# - Falls back through hierarchy when files aren't found
# - Enables context-aware file discovery based on current location
#
# Configuration Management
# - Merges configurations from multiple sources in priority order
# - Integrates environment variables (hikma_key_* -> hikma.key.*)
# - Processes command-line arguments (--hikma.key=value)
# - Provides unified configuration access with caching
#
# File Resolution Priority (Highest to Lowest):
# 1. Override directory     --hikma.home.config=/path/.hikma
# 2. Concern-level          <workspace>/<category>/<concern>/.hikma/
# 3. Category-level         <workspace>/<category>/.hikma/
# 4. Workspace-level        ${hikma_dir__workspace}/.hikma/
# 5. CLI level              ${hikma_dir__cli}/template/.hikma/
#
# Configuration Priority (Highest to Lowest):
# 1. Command-line arguments   --hikma.key=value
# 2. Environment variables    hikma_key_* -> hikma.key.*
# 3. Override directory       --hikma.dir.config=/path/.hikma
# 4. Concern-level config     workspace>/<category>/<concern>/.hikma/config
# 5. Category-level config    <workspace>/<category>/.hikma/config
# 6. Workspace-level config   ${hikma_home_workspace}/.hikma/config
# 7. CLI template config      ${hikma_home_cli}/template/.hikma/config
#
# Required Global Variables
# - hikma_dir__cli       : Path to Hikma CLI installation. Set by the installer.
# - hikma_dir__workspace : Path to Hikma workspace root

# Global state
declare -gA hikma_config=()
declare -gA _hikma_config_cache=()
declare -g _hikma_override_dir=""

# Validates required global variables
hikma::config::_validate_globals() {
    local errors=()
    
    [[ -z "${hikma_dir__cli:-}" ]] && errors+=("hikma_dir__cli is not set")
    [[ -z "${hikma_dir__workspace:-}" ]] && errors+=("hikma_dir__workspace is not set")
    
    if (( ${#errors[@]} > 0 )); then
        log_message "${errors[@]}" "error" 
        return ${hikma_code__fatal}
    fi

    hikma::check::vars_required "hikma_dir__template" "hikma_dir__workspace"

    
    # Validate paths exist
    [[ ! -d "${hikma_dir__cli}" ]] && {
        log_message "hikma_dir__cli directory does not exist: ${hikma_dir__cli}" "error"
        return ${hikma_code__fatal}
    }
    
    [[ ! -d "${hikma_dir__workspace}" ]] && {
        echo "hikma_dir__workspace directory does not exist: ${hikma_dir__workspace}" "error"
        return 1
    }
    
    return 0
}

##
# Gets the current hierarchy context (concern, category, etc.)
#
# @echo JSON-like structure with current context info
#
hikma::config::_get_context() {
    local current_dir
    current_dir=$(pwd -P)
    local workspace_dir
    workspace_dir=$(realpath "$hikma_dir__workspace")
    
    local context="workspace"
    local category=""
    local concern=""
    
    if [[ "$current_dir" == "$workspace_dir"/* ]]; then
        local rel_path="${current_dir#$workspace_dir/}"
        local parts=("${(@s:/:)rel_path}")
        
        if (( ${#parts[@]} >= 1 )); then
            category="${parts[1]}"
            context="category"
        fi
        
        if (( ${#parts[@]} >= 2 )); then
            concern="${parts[2]}"
            context="concern"
        fi
    fi
    
    echo "context=$context category=$category concern=$concern"
}

##
# Gets the list of all potential .hikma directories to search
#
# Priority order (highest to lowest):
# 1. Override directory (from CLI or env)
# 2. Concern-level
# 3. Category-level
# 4. Workspace-level
# 5. CLI template
#
# @return A newline-separated list of absolute directory paths
#
hikma::config::_get_search_paths() {
    local search_paths=()
    local seen_paths=()
    
    # Helper to add unique paths
    _add_unique_path() {
        local path="$1"
        local realpath
        realpath=$(realpath "$path" 2>/dev/null) || return
        
        # Check if already added
        local p
        for p in "${seen_paths[@]}"; do
            [[ "$p" == "$realpath" ]] && return
        done
        
        seen_paths+=("$realpath")
        search_paths+=("$realpath")
    }
    
    # 1. Override directory (highest priority)
    if [[ -n "$_hikma_override_dir" && -d "$_hikma_override_dir" ]]; then
        _add_unique_path "$_hikma_override_dir"
    fi
    
    # 2-4. Walk up from current directory to workspace root
    local current_dir
    current_dir=$(pwd -P)
    local workspace_dir
    workspace_dir=$(realpath "$hikma_dir__workspace")
    
    while [[ "$current_dir" != "/" ]]; do
        if [[ -d "$current_dir/.hikma" ]]; then
            _add_unique_path "$current_dir/.hikma"
        fi
        
        # Stop after processing workspace directory
        if [[ "$current_dir" == "$workspace_dir" ]]; then
            break
        fi
        
        current_dir=$(dirname "$current_dir")
    done
    
    # 5. CLI template directory (lowest priority)
    if [[ -d "$hikma_dir__cli/template/.hikma" ]]; then
        _add_unique_path "$hikma_dir__cli/template/.hikma"
    fi
    
    printf '%s\n' "${search_paths[@]}"
}

##
# Finds the absolute path of a specific file within the .hikma hierarchy
#
# @param $1 - The relative path of the file to find
# @echo The full absolute path to the found file
# @return 0 on success, 1 on failure
#
hikma::config::find_file() {
    local relative_path="$1"
    
    if [[ -z "$relative_path" ]]; then
        echo "ERROR: hikma::config::find_file requires a relative file path" >&2
        return 1
    fi
    
    hikma::config::_validate_globals || return 1
    
    local search_path
    while IFS= read -r search_path; do
        local full_path="$search_path/$relative_path"
        if [[ -f "$full_path" ]]; then
            echo "$full_path"
            return 0
        fi
    done < <(hikma::config::_get_search_paths)
    
    return 1
}

##
# Finds a file at a specific hierarchy level only
#
# @param $1 - The relative path of the file to find
# @param $2 - The level: "concern"|"category"|"workspace"|"cli"|"override"
# @echo The full absolute path to the found file
# @return 0 on success, 1 on failure
#
hikma::config::find_file_at_level() {
    local relative_path="$1"
    local level="$2"
    local search_dir=""
    
    if [[ -z "$relative_path" || -z "$level" ]]; then
        echo "ERROR: hikma::config::find_file_at_level requires both path and level" >&2
        return 1
    fi
    
    hikma::config::_validate_globals || return 1
    
    case "$level" in
        override)
            [[ -n "$_hikma_override_dir" ]] && search_dir="$_hikma_override_dir"
            ;;
        concern)
            search_dir="$(pwd -P)/.hikma"
            ;;
        category)
            local current_dir
            current_dir=$(pwd -P)
            local workspace_dir
            workspace_dir=$(realpath "$hikma_dir__workspace")
            
            if [[ "$current_dir" == "$workspace_dir"/* && "$current_dir" != "$workspace_dir" ]]; then
                local parent_dir
                parent_dir=$(dirname "$current_dir")
                if [[ "$parent_dir" == "$workspace_dir"/* || "$parent_dir" == "$workspace_dir" ]]; then
                    search_dir="$parent_dir/.hikma"
                fi
            fi
            ;;
        workspace)
            search_dir="$hikma_dir__workspace/.hikma"
            ;;
        cli)
            search_dir="$hikma_dir__cli/template/.hikma"
            ;;
        *)
            echo "ERROR: Invalid level '$level'. Valid levels: override, concern, category, workspace, cli" >&2
            return 1
            ;;
    esac
    
    if [[ -n "$search_dir" && -f "$search_dir/$relative_path" ]]; then
        echo "$search_dir/$relative_path"
        return 0
    fi
    
    return 1
}

##
# Lists all files matching a pattern in the hierarchy
#
# @param $1 - Glob pattern (e.g., "templates/*.org")
# @echo Newline-separated list of absolute paths
#
hikma::config::list_files() {
    local pattern="$1"
    local found_files=()
    
    hikma::config::_validate_globals || return 1
    
    local search_path
    while IFS= read -r search_path; do
        local matches=("$search_path"/$~pattern(N))
        if (( ${#matches[@]} > 0 )); then
            found_files+=("${matches[@]}")
        fi
    done < <(hikma::config::_get_search_paths)
    
    # Remove duplicates while preserving order
    local -A seen=()
    local file
    for file in "${found_files[@]}"; do
        local basename="${file:t}"
        if [[ -z "${seen[$basename]}" ]]; then
            seen[$basename]=1
            echo "$file"
        fi
    done
}

##
# Gets all instances of a file for merging (lowest to highest priority)
#
# @param $1 - The relative path of the file
# @return Newline-separated list of absolute paths
#
hikma::config::_get_all_files_for_merging() {
    local relative_path="$1"
    local files=()
    
    local search_path
    while IFS= read -r search_path; do
        local full_path="$search_path/$relative_path"
        [[ -f "$full_path" ]] && files+=("$full_path")
    done < <(hikma::config::_get_search_paths)
    
    # Reverse order for merging (lowest to highest priority)
    local i
    for ((i = ${#files[@]}; i > 0; i--)); do
        echo "${files[i]}"
    done
}

################################################################################
# SECTION 2: HIKMA CONFIGURATION MANAGEMENT FRAMEWORK
# Namespace: hikma::config
################################################################################

##
# Reads a properties file into an associative array
#
# @param $1 - Path to properties file
# @param $2 - Name of destination associative array
#
hikma::config::_read_props_from_file() {
    local props_file="$1"
    local dest_array_name="$2"
    
    [[ -f "$props_file" ]] || return 1
    
    # Use eval to work with the named array
    local line key value
    while IFS= read -r line || [[ -n "$line" ]]; do
        # Skip comments and empty lines
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ -z "${line// /}" ]] && continue
        [[ "$line" != *"="* ]] && continue
        
        # Remove carriage returns
        line="${line//$'\r'/}"
        
        # Extract key and value
        key="${line%%=*}"
        value="${line#*=}"
        
        # Trim whitespace
        key="${key## ##}" key="${key%% ##}"
        value="${value## ##}" value="${value%% ##}"
        
        # Store in array
        eval "${dest_array_name}[\$key]=\$value"
    done < "$props_file"
    
    return 0
}

##
# Reads environment variables into config array
#
# @param $1 - Name of destination associative array
#
hikma::config::_read_props_from_env() {
    local dest_array_name="$1"
    local prefix="HIKMA_"
    
    # Get all environment variables starting with HIKMA_
    local var
    for var in ${(k)parameters[(I)${prefix}*]}; do
        # Skip internal override variable
        [[ "$var" == "hikma_dir__config_OVERRIDE" ]] && continue
        
        # Convert HIKMA_FOO_BAR to hikma.foo.bar
        local key="${var:l}"  # Convert to lowercase
        key="${key//_/.}"     # Replace _ with .
        
        eval "${dest_array_name}[\$key]=\${(P)var}"
    done
}

##
# Parses command-line arguments for configuration
#
# @param $@ - Command-line arguments
# @echo Remaining arguments (non-config)
#
hikma::config::_parse_cli_args() {
    local -a remaining_args=()
    local arg key value
    
    for arg in "$@"; do
        case "$arg" in
            --hikma.home.config=*)
                # Set the override directory for FS framework
                _hikma_override_dir="${arg#*=}"
                if [[ ! -d "$_hikma_override_dir" ]]; then
                    echo "WARNING: Override directory does not exist: $_hikma_override_dir" >&2
                fi
                ;;
            --hikma.*=*)
                # Extract key and value
                key="${arg%%=*}"
                key="${key#--}"
                value="${arg#*=}"
                # Store in temporary array (will be processed by caller)
                echo "CLI_ARG:$key=$value"
                ;;
            *)
                remaining_args+=("$arg")
                ;;
        esac
    done
    
    # Output remaining args
    printf '%s\n' "${remaining_args[@]}"
}

##
# Loads the hierarchical configuration
#
# @param $@ - Command-line arguments
# @return 0 on success, 1 on failure
#
hikma::config::load() {
    hikma::config::_validate_globals || return 1
    
    # Parse CLI arguments first
    local -a cli_config_lines=()
    local -a remaining_args=()
    local line
    
    while IFS= read -r line; do
        if [[ "$line" == CLI_ARG:* ]]; then
            cli_config_lines+=("${line#CLI_ARG:}")
        else
            remaining_args+=("$line")
        fi
    done < <(hikma::config::_parse_cli_args "$@")
    
    # Build cache key
    local cache_key_parts=()
    
    # Add override dir to cache key
    cache_key_parts+=("override:$_hikma_override_dir")
    
    # Add all config files with timestamps
    local config_file
    while IFS= read -r config_file; do
        local mtime
        if command -v stat >/dev/null 2>&1; then
            mtime=$(stat -c %Y "$config_file" 2>/dev/null || stat -f %m "$config_file" 2>/dev/null || echo "0")
        else
            mtime="0"
        fi
        cache_key_parts+=("file:$config_file:$mtime")
    done < <(hikma::config::_get_all_files_for_merging "config")
    
    # Add environment variables
    local var
    for var in ${(k)parameters[(I)HIKMA_*]}; do
        [[ "$var" == "hikma_dir__config_OVERRIDE" ]] && continue
        cache_key_parts+=("env:$var=${(P)var}")
    done
    
    # Add CLI config
    cache_key_parts+=("${cli_config_lines[@]}")
    
    # Generate cache key
    local cache_key
    cache_key=$(printf '%s\n' "${cache_key_parts[@]}" | md5sum 2>/dev/null | cut -d' ' -f1)
    [[ -z "$cache_key" ]] && cache_key="${cache_key_parts[*]}"
    
    # Check cache
    if [[ -n "${_hikma_config_cache[$cache_key]:-}" ]]; then
        eval "hikma_config=(${_hikma_config_cache[$cache_key]})"
        return 0
    fi
    
    # Build configuration (cache miss)
    local -A merged_config=()
    
    # 1. Merge config files (lowest to highest priority)
    while IFS= read -r config_file; do
        hikma::config::_read_props_from_file "$config_file" merged_config
    done < <(hikma::config::_get_all_files_for_merging "config")
    
    # 2. Merge environment variables
    hikma::config::_read_props_from_env merged_config
    
    # 3. Merge CLI arguments (highest priority)
    local cli_line
    for cli_line in "${cli_config_lines[@]}"; do
        local key="${cli_line%%=*}"
        local value="${cli_line#*=}"
        merged_config[$key]="$value"
    done
    
    # Store in cache
    local cache_value
    cache_value=$(declare -p merged_config)
    _hikma_config_cache[$cache_key]="${cache_value#*=}"
    
    # Update global config
    hikma_config=()
    local k v
    for k v in "${(@kv)merged_config}"; do
        hikma_config[$k]="$v"
    done
    
    return 0
}

##
# Gets a configuration value
#
# @param $1 - Configuration key
# @param $2 - Default value (optional)
# @echo The configuration value or default
#
hikma::config::get() {
    local key="$1"
    local default="${2:-}"
    echo "${hikma_config[$key]:-$default}"
}

##
# Gets a required configuration value
#
# @param $1 - Configuration key
# @echo The configuration value
# @return 0 on success, 1 if not found
#
hikma::config::get_required() {
    local key="$1"
    local value="${hikma_config[$key]:-}"
    
    if [[ -z "$value" ]]; then
        echo "ERROR: Required configuration key '$key' is not set" >&2
        return 1
    fi
    
    echo "$value"
}

##
# Checks if a configuration key exists
#
# @param $1 - Configuration key
# @return 0 if exists, 1 if not
#
hikma::config::has() {
    local key="$1"
    [[ -n "${hikma_config[$key]:-}" ]]
}

##
# Lists all configuration keys matching a pattern
#
# @param $1 - Pattern (optional, defaults to all)
# @echo Newline-separated list of keys
#
hikma::config::list_keys() {
    local pattern="${1:-*}"
    local key
    
    for key in "${(@k)hikma_config}"; do
        [[ "$key" == $~pattern ]] && echo "$key"
    done | sort
}

##
# Dumps the entire configuration (for debugging)
#
# @param $1 - Output format: "raw"|"pretty" (default: pretty)
#
hikma::config::dump() {
    local format="${1:-pretty}"
    
    case "$format" in
        raw)
            declare -p hikma_config
            ;;
        pretty)
            local key
            for key in "${(@k)hikma_config}" | sort; do
                printf "%-40s = %s\n" "$key" "${hikma_config[$key]}"
            done
            ;;
        *)
            echo "ERROR: Invalid format '$format'. Use 'raw' or 'pretty'" >&2
            return 1
            ;;
    esac
}

################################################################################
# SECTION 3: UTILITY FUNCTIONS
################################################################################

##
# Initializes the Hikma framework
#
# This should be called before using any other functions
#
# @param $@ - Command-line arguments to parse
#
hikma::init() {
    # Check for environment variable override
    if [[ -n "${hikma_dir__config:-}" && -d "${hikma_dir__config}" ]]; then
        _hikma_override_dir="${hikma_dir__config}"
    fi
    
    # Load configuration
    hikma::config::load "$@" || return 1
    
    return 0
}

##
# Gets the current context information
#
# @echo Human-readable context information
#
hikma::context() {
    local context_info
    context_info=$(hikma::config::_get_context)
    
    local context category concern
    eval "$context_info"
    
    echo "Current context: $context"
    [[ -n "$category" ]] && echo "Category: $category"
    [[ -n "$concern" ]] && echo "Concern: $concern"
}

# Export functions for use in subshells
export -f hikma::config::find_file
export -f hikma::config::find_file_at_level
export -f hikma::config::list_files
export -f hikma::config::get
export -f hikma::config::get_required
export -f hikma::config::has
export -f hikma::config::list_keys
export -f hikma::config::dump
export -f hikma::init
export -f hikma::context