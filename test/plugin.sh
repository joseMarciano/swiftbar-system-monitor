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
case "$*" in
  '-n hw.memsize') echo 8589934592 ;;
  '-n kern.memorystatus_vm_pressure_level') echo 1 ;;
esac
EOF
cat > "$tmp/bin/vm_stat" <<'EOF'
#!/bin/bash
cat <<'STATS'
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free: 1024.
Pages purgeable: 3072.
File-backed pages: 35584.
STATS
EOF
chmod +x "$tmp/bin/top" "$tmp/bin/sysctl" "$tmp/bin/vm_stat"

run_plugin() {
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" bash "$root/system-monitor.10s.sh" "$@"
}
assert_contains() {
  case "$1" in *"$2"*) ;; *) printf 'missing: %s\n%s\n' "$2" "$1" >&2; exit 1 ;; esac
}

output=$(run_plugin)
assert_contains "$output" 'CPU 15% · RAM 92% | color=#1B7755,#67D9A4'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'Processes: 2 total' \
  'CPU usage: 8.0% user, 7.0% sys, 85.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.' \
  'Processes: 2 total' \
  'CPU usage: 2.0% user, 3.0% sys, 95.0% idle'
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 5% · RAM 92%'
cat > "$tmp/bin/vm_stat" <<'EOF'
#!/bin/bash
printf '%s\n' 'Mach Virtual Memory Statistics: (page size of 16384 bytes)' 'Pages free: invalid.'
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 5% · RAM --'
assert_contains "$output" 'RAM indisponível'
cat > "$tmp/bin/vm_stat" <<'EOF'
#!/bin/bash
cat <<'STATS'
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free: 1024.
Pages purgeable: 3072.
File-backed pages: 35584.
STATS
EOF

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
assert_contains "$output" 'CPU -- · RAM -- | color=#475569,#CBD5E1'
assert_contains "$output" 'CPU indisponível'
assert_contains "$output" 'RAM indisponível'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: 8.0% user, 7.0% sys, 85.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.'
EOF
cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
case "$*" in
  '-n hw.memsize') echo 8589934592 ;;
  '-n kern.memorystatus_vm_pressure_level') echo 1 ;;
esac
EOF
cat > "$tmp/bin/ps" <<'EOF'
#!/bin/bash
cat <<'ROWS'
121 150.2 1048576 /Applications/Chrome Helper
50 150.2 2048 /usr/bin/worker|color=red
40 1.3 4096 /usr/bin/another process
41 19.5 8192 /usr/bin/third
42 0.2 16384 /usr/bin/fourth
43 0.1 32768 /usr/bin/fifth
44 0.05 65536 /usr/bin/sixth
ROWS
printf '45 4.0 1024 /usr/bin/tab\tname\n'
EOF
chmod +x "$tmp/bin/ps"
output=$(run_plugin)
assert_contains "$output" 'Top 5 CPU | color=#1B6EA8,#83C8FF'
assert_contains "$output" 'Top 5 RAM | color=#6847A4,#CBB5FF'
assert_contains "$output" 'Chrome Helper (PID 121): 150.2%'
assert_contains "$output" 'Chrome Helper (PID 121): 1.0 GiB'
case "$output" in *'worker|color=red'*) echo 'SwiftBar markup leaked' >&2; exit 1 ;; esac
cpu_section=${output#*Top 5 CPU | color=#1B6EA8,#83C8FF$'\n'}
cpu_section=${cpu_section%%---$'\n'Top 5 RAM*}
ram_section=${output#*Top 5 RAM | color=#6847A4,#CBB5FF$'\n'}
test "$(printf '%s\n' "$cpu_section" | grep -c 'PID ')" -eq 5
test "$(printf '%s\n' "$ram_section" | grep -c 'PID ')" -eq 5
case "$cpu_section" in 'worker color=red (PID 50): 150.2% | color=#1F2937,#F1F5F9'$'\n''Chrome Helper (PID 121): 150.2% | color=#1F2937,#F1F5F9'*) ;;
  *) printf 'wrong CPU order:\n%s\n' "$cpu_section" >&2; exit 1 ;;
esac
case "$cpu_section" in *'third (PID 41): 19.5%'*$'\n''another process (PID 40): 1.3%'*) ;;
  *) printf 'wrong CPU order for 19.5 and 1.3:\n%s\n' "$cpu_section" >&2; exit 1 ;;
esac
case "$ram_section" in 'Chrome Helper (PID 121): 1.0 GiB | color=#1F2937,#F1F5F9'*) ;;
  *) printf 'wrong RAM order:\n%s\n' "$ram_section" >&2; exit 1 ;;
esac

cat > "$tmp/bin/ps" <<'EOF'
#!/bin/bash
exit 1
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 15% · RAM 92%'
test "$(printf '%s\n' "$output" | grep -c '^indisponível | color=#1F2937,#F1F5F9$')" -eq 2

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

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
# top's 25% RAM reading intentionally disagrees with vm_stat's 92%.
printf '%s\n' 'CPU usage: 10.0% user, 15.0% sys, 75.0% idle' \
  'PhysMem: 2048M used (512M wired), 6144M unused.'
EOF
output=$(run_plugin)
case "$output" in 'CPU 25% · RAM 92% | color=#1B7755,#67D9A4'$'\n'*) ;;
  *) printf 'wrong healthy header:\n%s\n' "$output" >&2; exit 1 ;;
esac
assert_contains "$output" $'Top 5 CPU | color=#1B6EA8,#83C8FF\n'
assert_contains "$output" 'worker (PID 50): 150.2% | color=#1F2937,#F1F5F9'
assert_contains "$output" $'\n---\nTop 5 RAM | color=#6847A4,#CBB5FF\n'
assert_contains "$output" $'\n---\nRAM em % |'

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: 30.0% user, 35.0% sys, 35.0% idle' \
  'PhysMem: 2048M used (512M wired), 6144M unused.'
EOF
output=$(run_plugin)
case "$output" in 'CPU 65% · RAM 92% | color=#9A5E00,#FFD166'$'\n'*) ;;
  *) printf 'wrong warning header:\n%s\n' "$output" >&2; exit 1 ;;
esac

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: 40.0% user, 50.0% sys, 10.0% idle' \
  'PhysMem: 2048M used (512M wired), 6144M unused.'
EOF
output=$(run_plugin)
case "$output" in 'CPU 90% · RAM 92% | color=#B42332,#FF7A82'$'\n'*) ;;
  *) printf 'wrong critical CPU header:\n%s\n' "$output" >&2; exit 1 ;;
esac

cat > "$tmp/bin/top" <<'EOF'
#!/bin/bash
printf '%s\n' 'CPU usage: 10.0% user, 15.0% sys, 75.0% idle' \
  'PhysMem: 7570M used (1530M wired), 66M unused.'
EOF
printf '%s\n' values > "$mode_file"
output=$(run_plugin)
case "$output" in 'CPU 25% · RAM 7,4/8,0 GiB | color=#1B7755,#67D9A4'$'\n'*) ;;
  *) printf 'wrong normal pressure header:\n%s\n' "$output" >&2; exit 1 ;;
esac

cat > "$tmp/bin/vm_stat" <<'EOF'
#!/bin/bash
cat <<'STATS'
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free: 32768.
Pages purgeable: 65536.
File-backed pages: 163840.
STATS
EOF
cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
case "$*" in
  '-n hw.memsize') echo 8589934592 ;;
  '-n kern.memorystatus_vm_pressure_level') echo 1 ;;
esac
EOF
chmod +x "$tmp/bin/vm_stat" "$tmp/bin/sysctl"
printf '%s\n' percent > "$mode_file"
output=$(run_plugin)
assert_contains "$output" 'CPU 25% · RAM 50% | color=#1B7755,#67D9A4'
assert_contains "$output" 'RAM disponível: 4,0 GiB'

cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
case "$*" in
  '-n hw.memsize') echo 8589934592 ;;
  '-n kern.memorystatus_vm_pressure_level') echo 2 ;;
esac
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 25% · RAM 50% | color=#9A5E00,#FFD166'
cat > "$tmp/bin/sysctl" <<'EOF'
#!/bin/bash
case "$*" in
  '-n hw.memsize') echo 8589934592 ;;
  '-n kern.memorystatus_vm_pressure_level') echo 4 ;;
esac
EOF
output=$(run_plugin)
assert_contains "$output" 'CPU 25% · RAM 50% | color=#B42332,#FF7A82'

cat > "$tmp/bin/vm_stat" <<'EOF'
#!/bin/bash
cat <<'STATS'
Mach Virtual Memory Statistics: (page size of 4096 bytes)
Pages free: 131072.
Pages purgeable: 262144.
File-backed pages: 655360.
STATS
EOF
printf '%s\n' values > "$mode_file"
output=$(run_plugin)
assert_contains "$output" 'RAM 4,0/8,0 GiB'
assert_contains "$output" 'RAM disponível: 4,0 GiB'

cat > "$tmp/bin/vm_stat" <<'EOF'
#!/bin/bash
cat <<'STATS'
Mach Virtual Memory Statistics: (page size of 4096 bytes)
Pages free: 2097153.
Pages purgeable: 0.
File-backed pages: 0.
STATS
EOF
output=$(run_plugin)
assert_contains "$output" 'RAM --'
assert_contains "$output" 'RAM indisponível'
case "$output" in *'RAM disponível:'*) echo 'impossible available memory accepted' >&2; exit 1 ;; esac

printf '%s\n' 'system summary, process rankings, preferences and colors: ok'
