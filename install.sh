#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
modules=(terminal)

for module in "${modules[@]}"; do
    printf '\n==> Setting up %s\n' "$module"
    /bin/bash "$root/scripts/$module.sh" || {
        printf 'Setup stopped in %s. Resolve the error and rerun ./install.sh.\n' "$module" >&2
        exit 1
    }
done
printf '\nSetup complete. Open a new Zsh session in iTerm2.\n'
