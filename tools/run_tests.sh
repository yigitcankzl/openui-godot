#!/usr/bin/env bash
# One command for the whole headless test suite, used by CI and the README.
#
#   tools/run_tests.sh                    every tests/*.gd; the two stream fuzzers run a seed subset
#   tools/run_tests.sh --full             same, with the fuzzers at full size (~15 min)
#   tools/run_tests.sh stream_fuzz ...    only the named tests (file names without .gd)
#   tools/run_tests.sh --no-blank         skip the packaged-addon blank-project check
#
# Never calls a live model: live_smoke runs with `-- replay`. Full logs go to .home/test-logs/.
# A test passes when it exits 0 within its time limit and printed no SCRIPT ERROR.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -z "${GODOT:-}" ]] || ! command -v "$GODOT" >/dev/null 2>&1; then
	source tools/env.sh || exit 2
fi
export XDG_DATA_HOME="$ROOT/.home/data" XDG_CONFIG_HOME="$ROOT/.home/config" XDG_CACHE_HOME="$ROOT/.home/cache"

full=0 blank=1 only=()
for arg in "$@"; do
	case "$arg" in
		--full) full=1 ;;
		--no-blank) blank=0 ;;
		-h|--help) sed -n '2,9p' "$0"; exit 0 ;;
		-*) echo "unknown option: $arg" >&2; exit 2 ;;
		*) only+=("${arg%.gd}") ;;
	esac
done

LOGS="$ROOT/.home/test-logs"
rm -rf "$LOGS" && mkdir -p "$LOGS"
GD=(nice -n 10 "$GODOT" --headless --audio-driver Dummy --path "$ROOT")

# Known engine-only lines, dropped from the console (the logs keep everything):
# - the dummy renderer used by --headless has no material dependency tracking, so a material freed
#   together with its MeshInstance3D leaves a stale RID and Godot prints 'Parameter "material" is null'
#   from servers/rendering/dummy/.../material_storage.cpp (with a real renderer this never prints);
# - the engine's leak and resource reports printed at exit.
# Only the exact dummy-renderer pair is dropped; any other ERROR and every SCRIPT ERROR stays visible.
quiet() {
	awk '
		function release() { if (held != "") print held; held = "" }
		backtrace && /^[[:space:]]+(GDScript backtrace|\[[0-9]+\] )/ { next }
		{ backtrace = 0 }
		held != "" && /^[[:space:]]+at: material_get_instance_shader_parameters \(servers\/rendering\/dummy\// { held = ""; backtrace = 1; next }
		{ release() }
		/^ERROR: Parameter "material" is null\.$/ { held = $0; next }
		exit_at && /^[[:space:]]+at: / { exit_at = 0; next }
		{ exit_at = 0 }
		/^(WARNING: [0-9]+ ObjectDB instances? (was|were) leaked at exit|ERROR: [0-9]+ resources? still in use at exit|ERROR: [0-9]+ RID allocations of type .* (was|were) leaked at exit|ERROR: Pages in use exist at exit in PagedAllocator|WARNING: Leaked instance dependency)/ { exit_at = 1; next }
		/^(Godot Engine v|Leaked instance: |Resource still in use: |Orphan StringName: |Hint: Leaked instances)/ { next }
		/^[[:space:]]*$/ { next }
		{ print }
		END { release() }
	' "$1"
}

args_for() {
	case "$1" in
		live_smoke) echo "replay" ;;
		stream_fuzz) ((full)) || echo "--seeds 12" ;;
		world_stream_fuzz) ((full)) || echo "--seeds 12" ;;
	esac
}
limit_for() {
	case "$1" in
		stream_fuzz|world_stream_fuzz) ((full)) && echo 1500 || echo 300 ;;
		*) echo 300 ;;
	esac
}

if [[ ! -d .godot/imported ]]; then
	echo "Importing project (first run only)..."
	if ! timeout 900 "${GD[@]}" --import > "$LOGS/import.log" 2>&1; then
		quiet "$LOGS/import.log" | tail -20
		echo "import failed; see $LOGS/import.log" >&2
		exit 1
	fi
fi

tests=()
if ((${#only[@]})); then
	for name in "${only[@]}"; do
		[[ -f "tests/$name.gd" || "$name" == blank_project ]] || { echo "no such test: tests/$name.gd" >&2; exit 2; }
		[[ "$name" == blank_project ]] || tests+=("$name")
	done
	[[ " ${only[*]} " == *" blank_project "* ]] && blank=1 || blank=0
else
	for file in tests/*.gd; do tests+=("$(basename "$file" .gd)"); done
fi

names=() results=() times=() notes=()
failed=0
record() {
	names+=("$1"); results+=("$2"); times+=("$3"); notes+=("$4")
	[[ "$2" == PASS ]] || failed=$((failed + 1))
	printf '%-4s %-46s %5ss  %s\n' "$2" "$1" "$3" "$4"
}

for name in "${tests[@]}"; do
	log="$LOGS/$name.log"
	read -r -a extra <<< "$(args_for "$name")"
	start=$SECONDS
	if ((${#extra[@]})); then
		timeout "$(limit_for "$name")" "${GD[@]}" -s "tests/$name.gd" -- "${extra[@]}" > "$log" 2>&1
	else
		timeout "$(limit_for "$name")" "${GD[@]}" -s "tests/$name.gd" > "$log" 2>&1
	fi
	code=$?
	elapsed=$((SECONDS - start))
	note="$(quiet "$log" | grep -Ev '^(ERROR|WARNING|SCRIPT ERROR):|^\s+at: |^\s+GDScript backtrace|^\s+\[[0-9]+\]' | tail -1 | cut -c1-90)"
	if ((code == 124)); then
		record "$name" FAIL "$elapsed" "timed out"
	elif ((code != 0)); then
		record "$name" FAIL "$elapsed" "exit $code: $note"
	elif grep -q "SCRIPT ERROR:" "$log"; then
		record "$name" FAIL "$elapsed" "SCRIPT ERROR (exit 0)"
	else
		record "$name" PASS "$elapsed" "$note"
	fi
	if [[ "${results[-1]}" == FAIL ]]; then
		quiet "$log" | tail -25 | sed 's/^/     | /'
	fi
done

if ((blank)); then
	start=$SECONDS
	if out="$(tools/verify_blank_project.sh 2>&1)"; then
		record blank_project PASS $((SECONDS - start)) "packaged addons run in a blank project (core alone, core + world)"
	else
		record blank_project FAIL $((SECONDS - start)) "$(tail -1 <<< "$out" | cut -c1-90)"
		tail -40 <<< "$out" >&2  # the verifier's own error lines; its log folder is gone with the CI runner
	fi
fi

total=${#names[@]}
echo
echo "$((total - failed))/$total passed$( ((failed)) && echo ", $failed FAILED:" )"
for i in "${!names[@]}"; do [[ "${results[$i]}" == PASS ]] || echo "  - ${names[$i]}"; done
echo "Logs: $LOGS"
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
	{
		echo "| Test | Result | Time | Output |"
		echo "|---|---|---:|---|"
		for i in "${!names[@]}"; do
			echo "| ${names[$i]} | ${results[$i]} | ${times[$i]}s | ${notes[$i]//|/\\|} |"
		done
	} >> "$GITHUB_STEP_SUMMARY"
fi
((failed == 0))
