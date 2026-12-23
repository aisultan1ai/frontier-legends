#!/bin/sh
# Runs Blender, one process at a time across all sessions: this Mac has 8 GB of RAM and also runs Roblox Studio.
# Waits for its turn, then runs at low priority on 4 threads. Usage (same arguments as blender):
#   tools/blender/run_one.sh --background --factory-startup --python <script> -- <args>
exec /usr/bin/lockf -k "$HOME/Library/Caches/frontier-blender.lock" /usr/bin/nice -n 10 /opt/homebrew/bin/blender --threads 4 "$@"
