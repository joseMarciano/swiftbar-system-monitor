#!/bin/bash
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/bin"

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: invalid' 'PhysMem: invalid' \
  'CPU usage: 8.0% user, 7.0% sys, 85.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.'
EOF
cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
echo 8589934592
EOF
chmod +x "$tmp/bin/top" "$tmp/bin/sysctl"

run_plugin() {
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" bash "$root/system-monitor.10s.sh" "$@"
}
assert_contains() {
  case "$1" in *"$2"*) ;; *) printf 'missing: %s\n%s\n' "$2" "$1" >&2; exit 1 ;; esac
}

output=$(run_plugin)
assert_contains "$output" $'CPU 15% · RAM 92%\n---'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'Processes: 2 total' \
  'CPU usage: 8.0% user, 7.0% sys, 85.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.' \
  'Processes: 2 total' \
  'CPU usage: 2.0% user, 3.0% sys, 95.0% idle'
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 5% · RAM --'
assert_contains "$output" 'RAM indisponível'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: 8.0% user, 7.0% sys, 85.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.' 'CPU usage: invalid' \
  'PhysMem: 7570M used (1530M wired), 66M unused.'
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU -- · RAM 92%'
assert_contains "$output" 'CPU indisponível'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: 8.0% user, 7.0% sys, 85.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.'
EOF
cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
exit 1
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 15% · RAM --'
assert_contains "$output" 'RAM indisponível'

cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
echo 0
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 15% · RAM --'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
exit 1
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU -- · RAM --'
assert_contains "$output" 'CPU indisponível'
assert_contains "$output" 'RAM indisponível'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: 8.0% user, 7.0% sys, 85.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.'
EOF
cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
echo 8589934592
EOF
cat > "$tmp/bin/ps" <<'EOF'
#!/bin/bash
cat <<'ROWS'
121 150.2 1048576 /Applications/Chrome Helper
50 150.2 2048 /usr/bin/worker|color=red
40 40.0 4096 /usr/bin/another process
41 30.0 8192 /usr/bin/third
42 20.0 16384 /usr/bin/fourth
43 10.0 32768 /usr/bin/fifth
44 5.0 65536 /usr/bin/sixth
ROWS
printf '45 4.0 1024 /usr/bin/tab\tname\n'
EOF
chmod +x "$tmp/bin/ps"
output=$(run_plugin)
assert_contains "$output" 'Top 5 CPU'
assert_contains "$output" 'Top 5 RAM'
assert_contains "$output" 'Chrome Helper (PID 121): 150.2%'
assert_contains "$output" 'Chrome Helper (PID 121): 1.0 GiB'
case "$output" in *'worker|color=red'*) echo 'SwiftBar markup leaked' >&2; exit 1 ;; esac
cpu_section=${output#*Top 5 CPU$'\n'}
cpu_section=${cpu_section%%Top 5 RAM*}
ram_section=${output#*Top 5 RAM$'\n'}
test "$(printf '%s\n' "$cpu_section" | grep -c 'PID ')" -eq 5
test "$(printf '%s\n' "$ram_section" | grep -c 'PID ')" -eq 5
case "$cpu_section" in 'worker color=red (PID 50): 150.2%'$'\n''Chrome Helper (PID 121): 150.2%'*) ;;
  *) printf 'wrong CPU order:\n%s\n' "$cpu_section" >&2; exit 1 ;;
esac
case "$ram_section" in 'Chrome Helper (PID 121): 1.0 GiB'*) ;;
  *) printf 'wrong RAM order:\n%s\n' "$ram_section" >&2; exit 1 ;;
esac

cat > "$tmp/bin/ps" <<'EOF'
#!/bin/bash
exit 1
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 15% · RAM 92%'
test "$(printf '%s\n' "$output" | grep -c '^indisponível$')" -eq 2

cat > "$tmp/bin/ps" <<'EOF'
#!/bin/bash
printf '%s\n' '50 150.2 2048 /usr/bin/worker'
EOF
mode_file="$tmp/home/Library/Application Support/swiftbar-system-monitor/memory-mode"
output=$(run_plugin)
assert_contains "$output" 'RAM 92%'
assert_contains "$output" 'RAM em % |'
assert_contains "$output" 'checked=true'
run_plugin --set-memory-mode values
test "$(cat "$mode_file")" = values
output=$(run_plugin)
assert_contains "$output" 'RAM 7,4/8,0 GiB'
assert_contains "$output" 'RAM usada/total |'
run_plugin --set-memory-mode percent
test "$(cat "$mode_file")" = percent
output=$(run_plugin)
assert_contains "$output" 'RAM 92%'

printf '$(touch %s)\n' "$tmp/unsafe" > "$mode_file"
output=$(run_plugin)
test ! -e "$tmp/unsafe"
assert_contains "$output" 'RAM 92%'
printf '%s\n' 'values|bash=/bin/false' > "$mode_file"
output=$(run_plugin)
assert_contains "$output" 'RAM 92%'
if run_plugin --set-memory-mode invalid >/dev/null 2>&1; then
  echo 'invalid action accepted' >&2; exit 1
fi
test "$(cat "$mode_file")" = 'values|bash=/bin/false'

cat > "$tmp/bin/mv" <<'EOF'
#!/bin/bash
exit 1
EOF
cat > "$tmp/bin/osascript" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" > "$HOME/dialog"
EOF
chmod +x "$tmp/bin/mv" "$tmp/bin/osascript"
if run_plugin --set-memory-mode values >/dev/null 2>&1; then
  echo 'failed preference write accepted' >&2; exit 1
fi
test "$(cat "$mode_file")" = 'values|bash=/bin/false'
assert_contains "$(cat "$tmp/home/dialog")" 'Não foi possível salvar a preferência.'
test -z "$(find "$(dirname "$mode_file")" -name '.memory-mode.*' -print)"
output=$(SWIFTBAR_PLUGIN_PATH='/Users/me/SwiftBar Plugins/system-monitor.10s.sh' run_plugin)
assert_contains "$output" 'bash="/Users/me/SwiftBar Plugins/system-monitor.10s.sh" param1=--set-memory-mode param2=values terminal=false refresh=true'
printf '%s\n' 'system summary, process rankings and preferences: ok'
