#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>


# Display help information
handle_help() 
{
    local help_file="$(hikma_root)/doc/help.txt"
    
    if [[ ! -f "${help_file}" ]]; then
        log_message "Help file not found at ${help_file}" "error"
        return ${hikma_code__illegal_state}
    fi

    cat "${help_file}"
    return 0
}
