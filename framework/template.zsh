#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>

# Framework-level template utilities
# Generic functions for reading template files.

# TODO    

# Global cache for built configs
declare -gA _hikma_hikma_config_cache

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
required_template() {
    local value="$(_get_config "$1")"
    if [[ -z "$value" ]]; then
        log_message "Value not configured for key $1" "error"
        return "${hikma_code__fatal}"
    fi

    echo "$value"
}


# Get optional config, empty if missing.
# $1 - key
optional_template() {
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