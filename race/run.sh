#!/usr/bin/env bash
# Runs a build command as typed in a terminal, and writes its duration in seconds to a file.
# Usage: run.sh '<command>' <seconds-file>

set -uo pipefail
command="$1"
seconds_file="$2"

now() { python3 -c 'import time; print(time.time())'; }

printf '\033[1;35m❯\033[0m %s\n' "$command"
start=$(now)
$command
status=$?
end=$(now)
python3 -c "print(f'{$end - $start:.1f}')" > "$seconds_file"
exit $status
