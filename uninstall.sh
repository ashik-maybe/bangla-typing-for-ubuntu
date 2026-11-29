#!/usr/bin/env bash
# One-command undo for Bangla typing on Ubuntu/Debian systems.
set -euo pipefail

curl -fsSL https://raw.githubusercontent.com/ashik-maybe/bangla-typing-for-ubuntu/main/install.sh |
	bash -s -- --remove "$@"
