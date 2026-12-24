#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."
godot_bin="${GODOT_BIN:-godot}"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/t139-verify.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

run_godot() {
    local name="$1"
    shift
    local output="$scratch/$name.txt"
    if ! "$godot_bin" --headless --path . --log-file "$scratch/$name.log" "$@" >"$output" 2>&1; then
        cat "$output"
        return 1
    fi
    if grep -E -n 'SCRIPT ERROR|Parse Error|Shader compilation failed|SHADER ERROR|Autobattler model failed|T139_FAIL' "$output"; then
        cat "$output"
        return 1
    fi
}

run_godot scene --quit-after 2 res://attempts/autobattler/main.tscn
printf '%s\n' 'T139_PARSE main scene OK'
run_godot tests --script res://attempts/autobattler/bot/verify.gd
grep -E '^T139_(DETERMINISM|CHAIN|FONT|TESTS)' "$scratch/tests.txt"
grep -E -q '^T139_TESTS checks=[0-9]+ failures=0$' "$scratch/tests.txt"
run_godot capture --rendering-method gl_compatibility --script res://attempts/autobattler/view/capture.gd
grep -E '^T139_CAPTURE_(SMOKE|DONE)' "$scratch/capture.txt"
grep -E -q '^T139_CAPTURE_DONE count=5$' "$scratch/capture.txt"
run_godot single --script res://attempts/autobattler/bot/run.gd -- --bot=greedy --seed=1
grep -E '^AUTOBATTLER \{' "$scratch/single.txt"
run_godot batch --script res://attempts/autobattler/bot/run.gd -- --bot=greedy --seeds=1-200
grep -E '^AUTOBATTLER_BATCH \{' "$scratch/batch.txt"
exit 0
