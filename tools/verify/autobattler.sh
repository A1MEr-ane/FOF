#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."
godot_bin="${GODOT_BIN:-godot}"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/t140-verify.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
jobs=()

run_godot() {
    local name="$1"
    shift
    local output="$scratch/$name.txt"
    if ! "$godot_bin" --headless --path . --log-file "$scratch/$name.log" "$@" >"$output" 2>&1; then
        return 1
    fi
    ! grep -Eq 'SCRIPT ERROR|Parse Error|Shader compilation failed|SHADER ERROR|Autobattler model failed|T139_FAIL|T140_FAIL' "$output"
}

run_job() {
    local name="$1" output="$scratch/$1.txt"
    case "$name" in
        scene)
            run_godot "$name" --quit-after 2 res://attempts/autobattler/main.tscn &&
                printf '%s\n' 'T139_PARSE main scene OK'
            ;;
        tests)
            run_godot "$name" --script res://attempts/autobattler/bot/verify.gd &&
                grep -E '^T(139|140)_(DETERMINISM|CHAIN|FONT|WRAP|TESTS)' "$output" &&
                grep -Eq '^T139_TESTS checks=[0-9]+ failures=0$' "$output"
            ;;
        capture)
            run_godot "$name" --rendering-method gl_compatibility --script res://attempts/autobattler/view/capture.gd &&
                grep -E '^T140_CAPTURE_(SMOKE|FRAMING|REPLAY|DONE)' "$output" &&
                grep -Eq '^T140_CAPTURE_DONE count=8$' "$output"
            ;;
        single)
            run_godot "$name" --script res://attempts/autobattler/bot/run.gd -- --bot=greedy --seed=1 &&
                grep -E '^AUTOBATTLER \{' "$output"
            ;;
        batch)
            local style="$2" first="$3" last="$4"
            name="$name-$style-$first-$last"
            printf 'T140_SHARD bot=%s seeds=%s-%s\n' "$style" "$first" "$last"
            if run_godot "$name" --script res://attempts/autobattler/bot/run.gd -- "--bot=$style" "--seeds=$first-$last"; then
                grep -E '^AUTOBATTLER_BATCH \{' "$scratch/$name.txt" && return 0
            fi
            cat "$scratch/$name.txt"
            return 1
            ;;
    esac
}

run_worker() {
    local index="$1" failed=0
    while ((index < ${#jobs[@]})); do
        local args=()
        read -r -a args <<< "${jobs[$index]}"
        local output="$scratch/job-$index.txt"
        if ! run_job "${args[@]}" >"$output" 2>&1; then
            printf 'T140_FAIL %s\n' "${jobs[$index]}" >>"$output"
            if [[ "${args[0]}" != batch && -f "$scratch/${args[0]}.txt" ]]; then
                cat "$scratch/${args[0]}.txt" >>"$output"
            fi
            failed=1
        fi
        index=$((index + 4))
    done
    return "$failed"
}

if [[ "${1:-}" == --balance ]]; then
    for style in greedy build_blast build_fire build_blade; do
        for first in 1 11 21 31; do
            jobs+=("batch $style $first $((first + 9))")
        done
    done
elif (($# == 0)); then
    jobs+=(scene tests capture single)
    for first in 1 51 101 151; do
        jobs+=("batch greedy $first $((first + 49))")
    done
else
    printf 'Usage: %s [--balance]\n' "$0" >&2
    exit 2
fi

pids=()
for index in 0 1 2 3; do
    run_worker "$index" &
    pids+=("$!")
done
failed=0
for pid in "${pids[@]}"; do
    wait "$pid" || failed=1
done
for ((index = 0; index < ${#jobs[@]}; index++)); do
    cat "$scratch/job-$index.txt"
done
exit "$failed"
