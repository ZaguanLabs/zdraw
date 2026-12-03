# SPDX-License-Identifier: LicenseRef-Zsh
# Zsh licence: ../LICENCE
# Experimental inline values. Sourcing only defines functions.
() {
  builtin emulate -L zsh
  builtin setopt no_aliases
  builtin source "${1:A:h}/ui/core.zsh" || return
  builtin source "${1:A:h}/ui/inline-values.zsh"
} "${(%):-%x}"
