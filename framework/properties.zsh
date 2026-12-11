#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>

# ==============================================================================
# Hikma Configuration Management Framework (Merged Version)
# ==============================================================================
#
# Combines a robust, namespaced structure with intelligent property source handling.
#
# Priority Order (Highest to Lowest):
# 1. Command-line arguments   (--hikma.key=value)
# 2. Environment variables      (HIKMA_KEY_NAME -> hikma.key.name)
# 3. Concern-level config       (./.hikma/config)
# 4. Category-level config      (../.hikma/config)
# 5. Workspace-level config     ($hikma_workspace/.hikma/config)
# 6. Default template config    ($hikma_root/template/.hikma/config)
#

# --- Global State ---
declare -gA HIKMA_CONFIG
declare -gA _hikma_config_cache

# --- Private Helper Functions ---

##
# Reads a .properties file into a Zsh associative array.
#
# @param $1 - Path to the properties file.
# @param $2 - The name of the destination associative array (passed by reference).
#
_hikma::config::read_props_from_file() {
    local props_file="$1"
    local -n dest_array=$2 # Use nameref for direct modification

    [[ -f "$props_file" ]] || return 1

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" =~ ^\s*# || -z "$line" || "$line" != *"="* ]] && continue
        line=${line//$'\r'/}
        local key=${line%%=*}
        local value=${line#*=}
        key=${key## ##} key=${key%% ##}
        value=${value## ##} value=${value%% ##}
        dest_array[$key]=$value
    done < "$props_file"
    return 0
}

##
# Reads environment variables with a prefix into an associative array.
# *** Logic adapted from Grok's code for its superior key transformation. ***
#
# Transforms `HIKMA_DATABASE_USER` into `hikma.database.user`.
#
# @param $1 - The environment variable prefix (e.g., "HIKMA_").
# @param $2 - The name of the destination associative array (passed by reference).
#
_hikma::config::read_props_from_env() {
    local prefix="$1"
    local -n dest_array=$2

    local lower_prefix=${prefix:l}
    # Iterate over all parameters (environment variables) matching the prefix
    for var in ${(k)parameters[(I)${prefix}*]}; do
        local key="${var#$prefix}"    # Remove prefix
        key="${key:l}"                # Convert to lowercase
        key="${key//_/.}"             # Replace underscores with dots
        # Prepend the lowercase prefix (e.g., 'hikma.')
        key="${lower_prefix%_}.${key}"

        dest_array[$key]="${(P)var}"  # (P) gets value of variable named by $var
    done
}

##
# Finds all `.hikma/config` files from pwd up to the workspace root.
#
# @param $1 - The absolute path to the workspace root.
# @return A list of config files, ordered from workspace down to concern.
#
_hikma::config::find_ancestor_configs() {
    local workspace_root
    workspace_root=$(realpath "$1" 2>/dev/null)
    [[ -z "$workspace_root" ]] && return

    local current_dir
    current_dir=$(pwd -P)
    local config_files=()

    while [[ "$current_dir" != "/" && "$current_dir" != "$(dirname "$workspace_root")" ]]; do
        if [[ -f "$current_dir/.hikma/config" ]]; then
            config_files=("$current_dir/.hikma/config" "${config_files[@]}")
        fi
        current_dir=$(dirname "$current_dir")
    done
    
    [[ ${#config_files[@]} -gt 0 ]] && printf '%s\n' "${config_files[@]}"
}

# --- Public API ---

##
# Loads the hierarchical configuration.
#
# This is the main function. It processes all sources, merges them, and populates
# the global HIKMA_CONFIG array. It consumes --hikma.* arguments from $@.
#
# @param $@ - The script's command-line arguments.
#
hikma::config::load() {
    if [[ -z "$hikma_root" || -z "$hikma_workspace" ]]; then
        echo "ERROR: hikma_root and hikma_workspace must be set." >&2
        return 1
    fi
    
    # --- 1. Identify all configuration sources ---
    local default_config_file="$hikma_root/template/.hikma/config"
    local ancestor_config_files=(${(f)"$(_hikma::config::find_ancestor_configs "$hikma_workspace")"})
    
    local -A env_config
    _hikma::config::read_props_from_env "HIKMA_" env_config
    
    local -A cli_config
    local remaining_args=()
    for arg in "$@"; do
        case "$arg" in
            --hikma.*=*)
                local key="${arg#--}"
                key="${key%%=*}"
                local value="${arg#*=}"
                cli_config[$key]="$value"
                ;;
            *)
                remaining_args+=("$arg")
                ;;
        esac
    done
    set -- "${remaining_args[@]}"

    # --- 2. Generate Holistic Cache Key ---
    local cache_key_source=""
    local all_files=("$default_config_file" "${ancestor_config_files[@]}")
    for file in "${all_files[@]}"; do
        if [[ -f "$file" ]]; then
            local mtime=$(stat -c %Y "$file" 2>/dev/null || stat -f %m "$file" 2>/dev/null || echo "0")
            cache_key_source+="$file:$mtime;"
        fi
    done
    
    cache_key_source+="${(kv)env_config}"
    cache_key_source+="${(kv)cli_config}"
    
    local cache_key
    cache_key=$(echo "$cache_key_source" | md5sum 2>/dev/null | cut -d' ' -f1 || echo "$cache_key_source")

    # --- 3. Check Cache ---
    if [[ -n "${_hikma_config_cache[$cache_key]}" ]]; then
        eval "HIKMA_CONFIG=(${(P)_hikma_config_cache[$cache_key]})"
        return 0
    fi
    
    # --- 4. Build Configuration (Cache Miss) ---
    local -A temp_config
    _hikma::config::read_props_from_file "$default_config_file" temp_config
    for file in "${ancestor_config_files[@]}"; do
        _hikma::config::read_props_from_file "$file" temp_config
    done
    temp_config+=( "${(@kv)env_config}" )
    temp_config+=( "${(@kv)cli_config}" )

    # --- 5. Populate Global Config and Update Cache ---
    local cache_value
    cache_value=$(declare -p temp_config)
    _hikma_config_cache[$cache_key]="${cache_value#*=}"
    
    HIKMA_CONFIG=()
    HIKMA_CONFIG+=( "${(@kv)temp_config}" )
    return 0
}

##
# Retrieves a configuration value for a given key.
#
# @param $1 - The configuration key.
# @param $2 - (Optional) A default value.
#
hikma::config::get() {
    echo "${HIKMA_CONFIG[$1]:-$2}"
}

##
# Retrieves a required configuration value. Exits with an error if not found.
#
# @param $1 - The configuration key.
#
hikma::config::get_required() {
    local key="$1"
    local value="${HIKMA_CONFIG[$key]}"
    if [[ -z "$value" ]]; then
        echo "ERROR: Required configuration key '$key' is not set." >&2
        return 1
    fi
    echo "$value"
}

##
# Clears the entire configuration cache.
#
hikma::config::clear_cache() {
    _hikma_config_cache=()
}


































#!/bin/zsh

# Framework-level properties utilities
# Generic functions for reading and building configuration from multiple sources

# Global cache for built configs
declare -gA _hikma_config_cache

# Read properties file into an associative array
# Usage:
#   declare -A config
#   read_props_to_array "config.props" config
#   echo "Username: ${config[USERNAME]}"
# Assumes the second parameter is the name of an associative array that has been declared
_read_props_to_array() {
    local props_file="$1"
    # local -n props_array="$2"  # Name reference to the associative array - not supported in zsh
    local array_name="$2"

    if [[ ! -f "$props_file" ]]; then
        log_message "Properties file not found: $props_file" "ERROR"
        return 1
    fi
    
    while IFS= read -r line || [[ -n "$line" ]]; do
        # Skip empty lines and comments
        [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
        
        # Remove carriage returns
        line=$(echo "$line" | tr -d '\r')
        
        # Split on first equals sign
        local key="${line%%=*}"
        local value="${line#*=}"
        
        # Trim whitespace
        key=$(echo "$key" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        value=$(echo "$value" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        
        # Store in associative array
        # props_array["$key"]="$value" -> not supported in zsh
        eval "${array_name}[\$key]=\"\$value\""
    done < "$props_file"
    
    return 0
}


# Generate cache key from file paths and modification times
# $@ - list of config files
# Example: For files config1.prop (mtime: 1609459200) and config2.prop (mtime: 1609459300)
# Raw key: "config1.prop:1609459200;config2.prop:1609459300;"
# Final key: "a1b2c3d4e5f6..." (MD5 hash of raw key)
_generate_cache_key() {
    local cache_key=""
    local file
    
    for file in "$@"; do
        if [[ -f "$file" ]]; then
            # Include file path and modification time in cache key
            local mtime=$(stat -c %Y "$file" 2>/dev/null || stat -f %m "$file" 2>/dev/null || echo "0")
            cache_key="${cache_key}${file}:${mtime};"
        else
            cache_key="${cache_key}${file}:missing;"
        fi
    done
    
    # Create hash of the cache key for shorter storage
    echo "$cache_key" | md5sum 2>/dev/null | cut -d' ' -f1 || echo "$cache_key"
}


# Load the local Hikma configuration.
_load_config() {
    [[ -z "$configs_loaded" ]] || return 0
    declare -g configs_loaded
    declare -gA configs
    read_props_to_array "$hikma_workspace/.hikma_config" configs
    configs_loaded=1
}

# $1 - key
_get_config() {
    local key="$1"
    if [[ -z "$key" ]]; then
        log_message "Config key is required." "error"
        return "${hikma_code__wrong_input}"
    fi

    _load_config
    echo "${configs[$key]:-}"
}

# Get required config, error if missing.
# $1 - key
required_config() {
    local value="$(_get_config "$1")"
    if [[ -z "$value" ]]; then
        log_message "Value not configured for key $1" "error"
        return "${hikma_code__fatal}"
    fi

    echo "$value"
}


# Get optional config, empty if missing.
# $1 - key
optional_config() {
    local value="$(_get_config "$1")"
    if [[ -z "$value" ]]; then
        log_message "Value not configured for key $1" "warn"
        echo ""
    else
        echo "$value"
    fi
}




















#!/bin/zsh

# Framework-level properties utilities
# Generic functions for reading and building configuration from multiple sources

# Global cache for built configs
declare -gA _hikma_config_cache

# Read properties file into an associative array
# Usage:
#   declare -A config
#   read_props_to_array "config.props" config
#   echo "Username: ${config[USERNAME]}"
# Assumes the second parameter is the name of an associative array that has been declared


# Generate cache key from file paths and modification times
# $@ - list of config files
_generate_cache_key() {
    local cache_key=""
    local file
    
    for file in "$@"; do
        if [[ -f "$file" ]]; then
            # Include file path and modification time in cache key
            local mtime=$(stat -c %Y "$file" 2>/dev/null || stat -f %m "$file" 2>/dev/null || echo "0")
            cache_key="${cache_key}${file}:${mtime};"
        else
            cache_key="${cache_key}${file}:missing;"
        fi
    done
    
    # Create hash of the cache key for shorter storage
    echo "$cache_key" | md5sum 2>/dev/null | cut -d' ' -f1 || echo "$cache_key"
}

# Build a single configuration by merging multiple config files
# Files are processed in order: first file has lowest priority, last file has highest priority
# Usage: build_config <target_array_name> <low-priority-file> [higher-priority-files...]
# Returns: 0 on success, non-zero on error
build_config() {
    local target_array_name="$1"
    shift
    local config_files=("$@")
    
    if [[ ${#config_files[@]} -eq 0 ]]; then
        log_message "build_config: No config files provided" "error"
        return "${hikma_code__wrong_input}"
    fi
    
    # Generate cache key
    local cache_key="$(_generate_cache_key "${config_files[@]}")"
    
    # Check if we have a cached version
    if [[ -n "${_hikma_config_cache[$cache_key]}" ]]; then
        # Restore from cache
        eval "declare -gA ${target_array_name}=(${_hikma_config_cache[$cache_key]})"
        log_message "build_config: Loaded from cache for files: ${config_files[*]}" "debug"
        return 0
    fi
    
    # Clear the target array
    eval "declare -gA ${target_array_name}=()"
    
    # Process each config file in order (low to high priority)
    local file
    local temp_config_name="_temp_config_$$"
    
    for file in "${config_files[@]}"; do
        if [[ -f "$file" ]]; then
            # Create temporary array for this file
            eval "declare -A ${temp_config_name}=()"
            
            # Read file into temporary array
            if read_props_to_array "$file" "$temp_config_name"; then
                # Merge temporary array into target array
                eval "
                    local -A temp_array=(\"\${(@kv)${temp_config_name}[@]}\")
                    for key in \"\${(@k)temp_array}\"; do
                        ${target_array_name}[\$key]=\"\${temp_array[\$key]}\"
                    done
                "
                log_message "build_config: Merged config from $file" "debug"
            else
                log_message "build_config: Failed to read config file: $file" "error"
                return 1
            fi
            
            # Clean up temporary array
            eval "unset ${temp_config_name}"
        else
            log_message "build_config: Config file not found: $file (skipping)" "debug"
        fi
    done
    
    # Cache the result
    eval "local -A result_array=(\"\${(@kv)${target_array_name}[@]}\")"
    local cache_value=""
    for key in "${(@k)result_array}"; do
        # Escape quotes and special characters for storage
        local escaped_value="${result_array[$key]//\"/\\\"}"
        cache_value="${cache_value}[\$'${key//\'/\\\'}']=\$'${escaped_value//\'/\\\'}' "
    done
    _hikma_config_cache[$cache_key]="$cache_value"
    
    log_message "build_config: Built and cached config from files: ${config_files[*]}" "debug"
    return 0
}

# Clear the config cache (useful for testing or when files change externally)
clear_hikma_config_cache() {
    _hikma_config_cache=()
    log_message "Config cache cleared" "debug"
}

# Get cache statistics (useful for debugging)
get_hikma_config_cache_stats() {
    local cache_count=${#_hikma_config_cache[@]}
    echo "Config cache entries: $cache_count"
    
    if [[ $cache_count -gt 0 ]]; then
        echo "Cache keys:"
        for key in "${(@k)_hikma_config_cache}"; do
            echo "  $key"
        done
    fi
}













#!/bin/zsh

# Framework-level properties utilities
# Generic functions for reading and building configuration from multiple sources

# Global cache for built configs
declare -gA _hikma_config_cache

# Read properties file into an associative array
# (Keep existing _read_props_to_array function as is)

# NEW: Read environment variables with a specific prefix into an array
# Usage: _read_env_to_array "HIKMA_" config_array
_read_env_to_array() {
    local prefix="$1"
    local array_name="$2"
    
    # Get all environment variables with the prefix
    for var in ${(k)parameters[(I)${prefix}*]}; do
        # Convert HIKMA_CATEGORIES_FALLBACK to hikma.categories.fallback
        local key="${var:${#prefix}}"  # Remove prefix
        key="${key:l}"  # Convert to lowercase
        key="${key//_/.}"  # Replace _ with .
        key="${prefix:l:${#prefix}-1}.${key}"  # Prepend lowercased prefix without trailing _
        
        eval "${array_name}[\$key]=\"\${(P)var}\""
    done
}

# NEW: Build hierarchical configuration
# Usage: build_hierarchical_config target_array
# Loads configs in order: default -> workspace -> project -> env
build_hierarchical_config() {
    local target_array_name="$1"
    
    # Clear target array
    eval "declare -gA ${target_array_name}=()"
    
    # Generate cache key based on current location and env
    local cache_key="$(pwd):$(env | grep ^HIKMA_ | md5sum | cut -d' ' -f1)"
    
    # Check cache
    if [[ -n "${_hikma_config_cache[$cache_key]}" ]]; then
        eval "declare -gA ${target_array_name}=(${_hikma_config_cache[$cache_key]})"
        log_message "Loaded config from cache" "debug"
        return 0
    fi
    
    # Level 1: Default template config (lowest priority)
    local default_config="${hikma_root}/template/workspace/.hikma/config"
    if [[ -f "$default_config" ]]; then
        _read_props_to_array "$default_config" "$target_array_name"
        log_message "Loaded default config from $default_config" "debug"
    fi
    
    # Level 2: Workspace-level config
    if [[ -n "$hikma_workspace" && -f "$hikma_workspace/.hikma_config" ]]; then
        local temp_config="_temp_ws_config_$$"
        eval "declare -A ${temp_config}=()"
        _read_props_to_array "$hikma_workspace/.hikma_config" "$temp_config"
        
        # Merge into target (workspace overrides default)
        eval "
            local -A ws_array=(\"\${(@kv)${temp_config}[@]}\")
            for key in \"\${(@k)ws_array}\"; do
                ${target_array_name}[\$key]=\"\${ws_array[\$key]}\"
            done
        "
        eval "unset ${temp_config}"
        log_message "Loaded workspace config from $hikma_workspace/.hikma_config" "debug"
    fi
    
    # Level 3: Project-level config (if exists)
    local project_config="$(pwd)/.hikma/config"
    if [[ -f "$project_config" ]]; then
        local temp_config="_temp_proj_config_$$"
        eval "declare -A ${temp_config}=()"
        _read_props_to_array "$project_config" "$temp_config"
        
        # Merge into target (project overrides workspace)
        eval "
            local -A proj_array=(\"\${(@kv)${temp_config}[@]}\")
            for key in \"\${(@k)proj_array}\"; do
                ${target_array_name}[\$key]=\"\${proj_array[\$key]}\"
            done
        "
        eval "unset ${temp_config}"
        log_message "Loaded project config from $project_config" "debug"
    fi
    
    # Level 4: Environment variables (highest priority)
    local temp_config="_temp_env_config_$$"
    eval "declare -A ${temp_config}=()"
    _read_env_to_array "HIKMA_" "$temp_config"
    
    # Merge into target (env overrides all)
    eval "
        local -A env_array=(\"\${(@kv)${temp_config}[@]}\")
        for key in \"\${(@k)env_array}\"; do
            ${target_array_name}[\$key]=\"\${env_array[\$key]}\"
        done
    "
    eval "unset ${temp_config}"
    
    # Cache the result
    eval "local -A result_array=(\"\${(@kv)${target_array_name}[@]}\")"
    local cache_value=""
    for key in "${(@k)result_array}"; do
        local escaped_value="${result_array[$key]//\"/\\\"}"
        cache_value="${cache_value}[\$'${key//\'/\\\'}']=\$'${escaped_value//\'/\\\'}' "
    done
    _hikma_config_cache[$cache_key]="$cache_value"
    
    log_message "Built hierarchical config with ${#result_array[@]} keys" "debug"
    return 0
}

# Update existing functions to use hierarchical config
_load_config() {
    [[ -z "$configs_loaded" ]] || return 0
    declare -g configs_loaded
    declare -gA configs
    build_hierarchical_config configs
    configs_loaded=1
}