#!/usr/bin/env bash
set -euo pipefail

usage() {
    printf 'Usage: %s DIRECTORY [--overwrite]\n' "$0" >&2
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
    usage
    exit 2
fi

directory=$1
overwrite=false
if [[ $# -eq 2 ]]; then
    if [[ $2 != "--overwrite" ]]; then
        usage
        exit 2
    fi
    overwrite=true
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ ! -d $directory ]]; then
    printf 'Not a directory: %s\n' "$directory" >&2
    exit 2
fi

if [[ -n ${SELENITE_BIN:-} ]]; then
    selenite_bin=$SELENITE_BIN
elif [[ -x $script_dir/selenite ]]; then
    selenite_bin=$script_dir/selenite
else
    selenite_bin=selenite
fi
if ! command -v "$selenite_bin" >/dev/null 2>&1; then
    printf 'Selenite executable not found: %s\n' "$selenite_bin" >&2
    printf 'Install Selenite or set SELENITE_BIN to its executable path.\n' >&2
    exit 127
fi

shopt -s nullglob nocaseglob
inputs=("$directory"/*.mp3)
if [[ ${#inputs[@]} -eq 0 ]]; then
    printf 'No MP3 files found in: %s\n' "$directory" >&2
    exit 1
fi

converted=0
skipped=0
failed=0
for input in "${inputs[@]}"; do
    [[ -f $input ]] || continue
    output=${input%.*}.mp4

    if [[ ( -e $output || -L $output ) && $overwrite == false ]]; then
        printf 'Skipping existing output: %s\n' "$output"
        skipped=$((skipped + 1))
        continue
    fi

    printf 'Converting: %s -> %s\n' "$input" "$output"
    if "$selenite_bin" --audio-video "$input" "$output"; then
        converted=$((converted + 1))
    else
        printf 'Failed: %s\n' "$input" >&2
        failed=$((failed + 1))
    fi
done

printf 'Finished: %d converted, %d skipped, %d failed.\n' \
    "$converted" "$skipped" "$failed"
if [[ $failed -gt 0 ]]; then
    exit 1
fi
