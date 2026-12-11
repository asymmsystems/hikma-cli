#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT
#
# @author Fahim Farook <fahim@asymm.systems>

# Strict error handling
setopt ERR_EXIT
setopt PIPE_FAIL
setopt NO_UNSET

# Print line numbers with error
export PS4='LINENO:'

# Error codes
# 128+ error codes are fatal - hence exited
declare -gx hikma_code__fatal=128
declare -gx hikma_code__illegal_state=129
declare -gx hikma_code__wrong_usage=130
declare -gx hikma_code__wrong_input=131


# Debug status
[[ -z "${hikma_debug+x}" ]] && declare -gx hikma_debug=0

do_exit() {
    local code=$?
    if (( ${code} >= ${hikma_code__fatal} )); then
        log_message "Exiting due to fatal condition. ${hikma_fatal_message}"
        exit ${code}
    fi
}

trap 'do_exit' ERR
