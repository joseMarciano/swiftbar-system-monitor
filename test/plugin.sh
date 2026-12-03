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
printf '%s\n' 'system summary: ok'
