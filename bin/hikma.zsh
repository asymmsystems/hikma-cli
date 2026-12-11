#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>

# The Hikma main script.
# Loads the framework and features and delegates user commands
# to respective mapped functions in command_template.

# Absolute directory path of the script root directory
hikma::bin::_get_hikma_root() {
    # Prefer hikma_root from environment if set (by installer wrapper)
    if [[ -n "$hikma_root" ]] && [[ -d "$hikma_root" ]]; then
        echo "$(cd "$hikma_root" && pwd)"
        return 0
    fi
    
    # Fallback for development: calculate based on script's own location.
    echo "$(cd "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")/.." && pwd)"
    return 0
}

# Load modules from given directory
hikma::bin::_load_modules_from_dir() {
    # assert [[ -n $1 ]]
    local module_dir="$(hikma::bin::_get_hikma_root)/$1"
    
    setopt local_options null_glob
    if ! ls "${module_dir}"/*.zsh &>/dev/null; then
        echo "No .zsh modules found in: ${module_dir}"
        return 1
    fi
    
    for module in "${module_dir}"/*.zsh; do
        if [[ ! -r "${module}" ]]; then
            echo "No read permission for module: ${module}"
            return 1
        fi

        source "${module}"

        if [[ $? -ne 0 ]]; then
            echo "Failed to load module: ${module}."
            return 1
        fi

        if [[ "${hikma_debug}" == "1" ]]; then
            echo "Loaded module: ${module}."
        fi
    done

    return 0
}

# Load command templates from file
hikma::bin::_load_command_templates() {
    local command_template="$1"
    # assert [[ -n command_template ]]

    local template_file="$(hikma::bin::_get_hikma_root)/bin/command_template.txt"
    if [[ ! -f "${template_file}" ]]; then
        echo "Command templates file not found: $template_file."
        return 1
    fi

    local line_num=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        ((line_num++))
        
        # Skip empty lines and comments
        [[ -z "$line" || "$line" =~ ^[[:space:]]*# ]] && continue
        
        # Parse template line: pattern:handler_function:capture_var_names
        local parts=("${(@s/:/)line}")
        
        if [[ ${#parts[@]} -lt 2 ]]; then
            echo "Invalid template format at line $line_num: $line"
            return 1
        fi
        
        local pattern="${parts[1]}"

        # Store template
        eval "${command_template}[\"\${pattern}\"]=\"\${parts[1]}\""
        eval "${command_template}[\"\${pattern}__h__\"]=\"\${parts[2]}\""
    done < "${template_file}"

    if (( line_num <= 0 )); then
        echo "Comman template is empty"
        return 1
    fi
    
    if [[ "${hikma_debug}" == "1" ]]; then
        echo "Loaded command templates from $template_file"
    fi

    return 0
}


# Process command based on matched pattern
hikma::bin::_process_command() {
    declare -A command_template
    hikma::bin::_load_command_templates command_template
    # assert ${#command_template[@]} > 0

    local num_args=$#
    # Get all arguments except the last one
    local cmd_args=("${@:1:$((num_args-1))}")
    # Combine them into a string
    local cmd_line="${cmd_args[*]}"
    
    # Match command against patterns
    for key val in "${(@kv)command_template}"; do
        if [[ "$cmd_line" =~ $key ]]; then
            # Get handler details

            local handler_function=$command_template["${key}__h__"]
            
            # Get captures from regex match
            local -a captures=("${match[@]}")

            # Execute handler with captured arguments
            "$handler_function" "${captures[@]}"

            return $?
        fi
    done
    
    echo "Invalid command - ${cmd_line}. See help"
    return 1
}

hikma::bin::main() {
    if [[ $# -eq 0 ]]; then
        echo "Wrong command usage. Try hikma help"
        return 1
    fi

    # Load core framework modules
    hikma::bin::_load_modules_from_dir "./framework"

    # Load feature modules
    hikma::bin::_load_modules_from_dir "./feature"
    
    # Process the command
    hikma::bin::_process_command "$@"

    # Exit with exit code of last command
    exit $?
}

# Determine script source compatibility for both Bash and Zsh
if [ -n "$ZSH_VERSION" ]; then
  script_name="${(%):-%x}"
elif [ -n "$BASH_VERSION" ]; then
  script_name="${BASH_SOURCE[0]}"
else
  script_name="$0"
fi

# Run hikma::bin::main only if the script is executed directly (not sourced)
if [[ "$script_name" == "$0" ]]; then
  hikma::bin::main "$@"
fi
