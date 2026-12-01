#!/usr/bin/env bash
set -euo pipefail

TASK_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-godot}"
RUNNER=res://attempts/single_battle/tests/behavior_runner.gd

for arg in "$@"; do
	if [[ "$arg" == "--render-k01" ]]; then
		exec "$GODOT" --path "$TASK_ROOT" --script "$RUNNER" -- --scenario=K01 --strict "$@"
	fi
	if [[ "$arg" == "--watch" ]]; then
		exec "$GODOT" --path "$TASK_ROOT" --rendering-method gl_compatibility --script "$RUNNER" -- "$@"
	fi
done
if [[ "$#" -gt 0 ]]; then
	exec "$GODOT" --headless --path "$TASK_ROOT" --script "$RUNNER" -- --strict "$@"
fi

python3 - "$TASK_ROOT" "$GODOT" "$RUNNER" <<'PY'
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

root, godot, runner = sys.argv[1:]
scene = 'res://attempts/single_battle/main.tscn'
legacy = '--terrain=res://attempts/single_battle/map_style/grey_tide.json'
prefix = b'SINGLE_BATTLE '


def run(log_dir, name, *args):
    command = [godot, '--headless', '--path', root, '--log-file', str(log_dir / (name + '.log')), *args]
    try:
        # L07 runs forty full battles. Keep the original deadline for every other check.
        timeout = 600 if name == 'behavior-L07' else 120
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    except subprocess.TimeoutExpired as error:
        print((error.stdout or b'').decode(errors='replace'), file=sys.stderr)
        sys.exit(f'SINGLE BATTLE FAIL: {name} timed out')
    lines = result.stdout.splitlines()
    errors = [line for line in lines if b'ERROR:' in line and b'Condition "ret != noErr"' not in line]
    if result.returncode != 0 or errors:
        print(result.stdout.decode(errors='replace'), file=sys.stderr)
        sys.exit(f'SINGLE BATTLE FAIL: {name}, exit {result.returncode}')
    return lines


with tempfile.TemporaryDirectory(prefix='single-battle-') as directory:
    logs = Path(directory)
    listing = run(logs, 'behavior-list', '--script', runner, '--', '--list')
    case_ids = [line.split()[0].decode() for line in listing if re.match(rb'^[A-Z][0-9]{2}  ', line)]
    if len(case_ids) != 83 or len(set(case_ids)) != 83:
        sys.exit('SINGLE BATTLE FAIL: expected 83 distinct behavior scenarios')

    # Keep the per-process timeout while isolating the full-battle replays.
    replay_ids = ('F01', 'V03', 'G06', 'L07')
    batches = [[case for case in case_ids if case not in replay_ids], *([case] for case in replay_ids)]
    behavior = []
    for cases in batches:
        output = run(logs, 'behavior-' + cases[0], '--script', runner, '--',
                     '--scenario=' + ','.join(cases), '--strict')
        summary = f'T86 SUMMARY: {len(cases)} passed, 0 failed, {len(cases)} total'.encode()
        if summary not in output:
            sys.exit('SINGLE BATTLE FAIL: behavior summary missing or incomplete')
        behavior.extend(line for line in output if line != summary)
    show_notes = False
    for line in behavior:
        if line.startswith(b'PASS '):
            show_notes = line.startswith((b'PASS W', b'PASS A', b'PASS H', b'PASS F', b'PASS P', b'PASS G', b'PASS J', b'PASS K', b'PASS N', b'PASS R', b'PASS D', b'PASS O', b'PASS S', b'PASS L'))
            print(line.decode())
        elif show_notes and line.startswith(b'  . '):
            print(line.decode())
    print('T86 SUMMARY: 83 passed, 0 failed, 83 total', flush=True)

    presentation = run(logs, 'presentation', '--script', 'res://attempts/single_battle/tests/presentation.gd', '--', legacy)
    summary_sign = b'T90 PRESENTATION: 0 failures'
    summary = [line for line in presentation if line.startswith(summary_sign)]
    if len(summary) != 1:
        sys.exit('SINGLE BATTLE FAIL: presentation summary missing')
    print(summary[0].decode())
    map_checks = [line for line in presentation if line.startswith(b'T111 MAP:')]
    if len(map_checks) != 1:
        sys.exit('SINGLE BATTLE FAIL: map topology and decoration summary missing')
    print(map_checks[0].decode())

    lighthouse_view = run(logs, 'lighthouse-presentation', '--script',
                          'res://attempts/single_battle/tests/t125_presentation.gd', '--', '--map=lighthouse')
    if b'T125 PRESENTATION: 19 checks, 0 failures' not in lighthouse_view:
        print(b'\n'.join(lighthouse_view).decode(errors='replace'), file=sys.stderr)
        sys.exit('SINGLE BATTLE FAIL: Lighthouse presentation checks failed')
    print('T125 PRESENTATION: 19 checks, 0 failures')
    graybox_view = run(logs, 'lighthouse-graybox', '--script',
                       'res://attempts/single_battle/tests/t125_presentation.gd', '--', '--map=lighthouse', '--graybox')
    if b'T126 MAP: art and lamp alignment' not in lighthouse_view or b'T126 MAP: graybox' not in graybox_view:
        sys.exit('SINGLE BATTLE FAIL: Lighthouse art and graybox checks failed')
    print('T126 MAP: art and lamp alignment, graybox retained')

    water = run(logs, 'water-profile', '--script', 'res://attempts/single_battle/tests/presentation.gd',
                '--', legacy, '--test-water-deploy', '--params=res://attempts/single_battle/tests/water_deploy_profile.json')
    if b'T98 WATER PROFILE: 0 failures' not in water:
        sys.exit('SINGLE BATTLE FAIL: water profile summary missing')
    print('T98 WATER PROFILE: 0 failures')

    greytide = run(logs, 'greytide-v2', '--script', 'res://attempts/single_battle/tests/greytide_v2.gd')
    if b'T113 GREY TIDE: 0 failures' not in greytide or sum(line.startswith(b'T113 TIME ') for line in greytide) != 7:
        sys.exit('SINGLE BATTLE FAIL: Grey Tide v2 closure or timing results missing')
    for line in greytide:
        if line.startswith(b'T113 '):
            print(line.decode())

    replay_args = ('--', '--strategy=mixed', '--seed=7')
    outputs = [
        run(logs, 'replay-default', scene, *replay_args),
        run(logs, 'replay-camera', '--script', 'res://attempts/single_battle/tests/camera_replay.gd', *replay_args),
    ]
    if b'T90 CAMERA REPLAY: zoomed and panned' not in outputs[1]:
        sys.exit('SINGLE BATTLE FAIL: the camera replay did not exercise both motions')
    replays = []
    for attempt, output in enumerate(outputs, 1):
        records = [line for line in output if line.startswith(prefix)]
        if len(records) != 1:
            sys.exit(f'SINGLE BATTLE FAIL: replay {attempt} emitted {len(records)} result records')
        replays.append(records[0])
    if replays[0] != replays[1]:
        sys.exit('SINGLE BATTLE FAIL: camera motion changed the same-seed SINGLE_BATTLE record')
    result = json.loads(replays[0][len(prefix):])
    kinds = ('ghost', 'assassin', 'giant', 'lich')
    if result['outcome'] not in ('WON', 'LOST') or not all(result['unit_results'][kind]['deployed'] for kind in kinds):
        sys.exit('SINGLE BATTLE FAIL: mixed replay did not finish or did not deploy all four undead kinds')
    digest = hashlib.sha256(replays[0]).hexdigest()
    print(f"T90 CAMERA DETERMINISM: seed 7, {result['outcome']} at {result['ended_at']}s, SHA-256 {digest}")

    show_visual_notes = False
    for line in behavior:
        if line.startswith(b'PASS '):
            show_visual_notes = line.startswith(b'PASS V')
        elif show_visual_notes and line.startswith(b'  . '):
            print(line.decode())
PY

exit 0
