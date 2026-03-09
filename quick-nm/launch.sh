#!/usr/bin/env bash
# Launch the quick-nm network manager GUI
# Usage: bash launch.sh
exec quickshell -p "$(dirname "$(realpath "$0")")"
