#!/bin/zsh
#
# Copyright (c) 2025 Asymm (Pvt) Ltd ([asymm} systems)
# SPDX-License-Identifier: MIT

# This file provides the shell configuration for the {{hikma_id__project}}.
# It sets up environment variables and paths required for Hikma binaries and
# completions, primarily targeting zsh shells. 
#
# This file is intended to be sourced from user shell rc files such as 
# ~/.zshrc via the Hikma installer or setup scripts.
#
# @author Fahim Farook <fahim@asymm.systems>

# Environment variables that {{hikma_id__project}} set by installer
export hikma_dir__cli="{{hikma_dir__target_libexec}}"
export hikma_dir__template="{{hikma_dir__target_template}}"

# Environment variables that {{hikma_id__project}} initialization
export hikma_dir__template="{{hikma_dir__target_template}}"

# Add {{hikma_dir__target_bin}} to PATH only if it's not already included
if [[ ":$PATH:" != *":{{hikma_dir__target_bin}}:"* ]]; then
  export PATH="{{hikma_dir__target_bin}}:$PATH"
fi

# zsh completions
if [ -n "\$ZSH_VERSION" ]; then
    fpath=({{hikma_dir__target_completion}} \$fpath)

    if ! whence compinit >/dev/null 2>&1 && ! (declare -f compinit >/dev/null 2>&1) ; then
        autoload -Uz compinit
        compinit
    fi
fi
