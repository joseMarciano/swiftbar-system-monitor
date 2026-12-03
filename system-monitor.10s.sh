#!/bin/bash
# <xbar.title>System Monitor</xbar.title>
# <xbar.desc>CPU and RAM for the local Mac</xbar.desc>
export LC_ALL=C

cpu='' used_kib='' total_kib=''

read_mode() {
  local file="$HOME/Library/Application Support/swiftbar-system-monitor/memory-mode"
  if [ -r "$file" ] && [ "$(cat "$file")" = values ]; then
    printf '%s\n' values
  else
    printf '%s\n' percent
  fi
}

set_mode() {
  case "${1-}" in percent|values) ;; *) return 2 ;; esac
  local dir="$HOME/Library/Application Support/swiftbar-system-monitor" temp=''
  if mkdir -p -m 700 "$dir" &&
     temp=$(mktemp "$dir/.memory-mode.XXXXXX") &&
     chmod 600 "$temp" &&
     printf '%s\n' "$1" > "$temp" &&
     mv -f "$temp" "$dir/memory-mode"; then
    return 0
  fi
  if [ -n "$temp" ]; then rm -f "$temp"; fi
  osascript -e 'display alert "System Monitor" message "Não foi possível salvar a preferência." as critical'
  return 1
}

system_snapshot() {
  local snapshot bytes
  snapshot=$(top -l 2 -s 1 -n 0 2>/dev/null) || snapshot=''
  snapshot=$(printf '%s\n' "$snapshot" | awk '/^Processes: / { sample="" } {
    sample=sample $0 ORS
  } END { printf "%s", sample }')
  cpu=$(printf '%s\n' "$snapshot" | awk '/^CPU usage: / {
    value=""
    if (match($0, /[0-9]+([.][0-9]+)?% idle/)) {
      idle=substr($0, RSTART, RLENGTH)+0
      if (idle>=0 && idle<=100) value=sprintf("%.0f", 100-idle)
    }
  } END { if (value!="") print value }')
  used_kib=$(printf '%s\n' "$snapshot" | awk '
    $1=="PhysMem:" {
      value=""
      if ($3=="used" && $2 ~ /^[0-9]+([.][0-9]+)?[KMG]$/) {
        unit=substr($2,length($2)); size=substr($2,1,length($2)-1)+0
        scale=(unit=="G" ? 1048576 : unit=="M" ? 1024 : 1)
        value=sprintf("%.0f",size*scale)
      }
    } END { if (value!="") print value }')
  bytes=$(sysctl -n hw.memsize 2>/dev/null) || bytes=''
  case "$bytes" in
    ''|*[!0-9]*) ;;
    *) if [ "$bytes" -gt 0 ]; then total_kib=$((bytes / 1024)); fi ;;
  esac
  if [ -n "$used_kib" ] && [ -n "$total_kib" ] &&
     [ "$used_kib" -gt "$total_kib" ]; then used_kib=''; fi
}

render_summary() {
  local cpu_text='--' ram_text='--'
  if [ -n "$cpu" ]; then cpu_text="$cpu%"; fi
  if [ -n "$used_kib" ] && [ -n "$total_kib" ]; then
    if [ "$mode" = values ]; then
      ram_text=$(awk -v used="$used_kib" -v total="$total_kib" \
        'BEGIN { printf "%.1f/%.1f GiB", used/1048576, total/1048576 }')
      ram_text=${ram_text//./,}
    else
      ram_text=$(awk -v used="$used_kib" -v total="$total_kib" \
        'BEGIN { printf "%.0f%%", 100*used/total }')
    fi
  fi
  printf 'CPU %s · RAM %s\n---\n' "$cpu_text" "$ram_text"
  if [ "$cpu_text" = '--' ]; then printf '%s\n' 'CPU indisponível'; fi
  if [ "$ram_text" = '--' ]; then printf '%s\n' 'RAM indisponível'; fi
}

process_snapshot() {
  local raw
  process_error=0
  raw=$(ps -A -o pid= -o %cpu= -o rss= -o comm= 2>/dev/null) || {
    process_error=1
    processes=''
    return
  }
  processes=$(printf '%s\n' "$raw" | awk '
    $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+([.][0-9]+)?$/ && $3 ~ /^[0-9]+$/ {
      pid=$1; cpu=$2; rss=$3
      sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+([.][0-9]+)?[[:space:]]+[0-9]+[[:space:]]*/, "")
      sub(/^.*\//, "")
      gsub(/[[:cntrl:]|]/, " ")
      if ($0=="") $0="unknown"
      printf "%s\t%s\t%s\t%s\n", pid, cpu, rss, $0
    }')
  [ -n "$processes" ] || process_error=1
}

rank_processes() {
  local column="$1" tab
  tab=$(printf '\t')
  printf '%s\n' "$processes" |
    sort -t "$tab" -k"$column,$column"nr -k1,1n | head -n 5
}

render_rank() {
  local kind="$1" column pid percent rss name amount
  case "$kind" in cpu) column=2 ;; ram) column=3 ;; esac
  printf 'Top 5 %s\n' "$(printf '%s' "$kind" | tr '[:lower:]' '[:upper:]')"
  if [ "$process_error" -ne 0 ]; then printf '%s\n' 'indisponível'; return; fi
  rank_processes "$column" | while IFS="$(printf '\t')" read -r pid percent rss name; do
    if [ "$kind" = cpu ]; then amount="$percent%"; else
      amount=$(awk -v k="$rss" 'BEGIN {
        if (k>=1048576) printf "%.1f GiB", k/1048576
        else if (k>=1024) printf "%.0f MiB", k/1024
        else printf "%.0f KiB", k
      }')
    fi
    printf '%s (PID %s): %s\n' "$name" "$pid" "$amount"
  done
}

render_processes() {
  render_rank cpu
  render_rank ram
}

render_options() {
  local plugin_path percent_checked='' values_checked=''
  plugin_path=${SWIFTBAR_PLUGIN_PATH:-$0}
  case "$plugin_path" in
    /*) ;;
    *) plugin_path=$(cd "$(dirname "$plugin_path")" && pwd -P)/$(basename "$plugin_path") ;;
  esac
  if [ "$mode" = percent ]; then percent_checked=' checked=true'
  else values_checked=' checked=true'; fi
  printf 'RAM em %% | bash="%s" param1=--set-memory-mode param2=percent terminal=false refresh=true%s\n' "$plugin_path" "$percent_checked"
  printf 'RAM usada/total | bash="%s" param1=--set-memory-mode param2=values terminal=false refresh=true%s\n' "$plugin_path" "$values_checked"
}

if [ "${1-}" = '--set-memory-mode' ]; then
  [ "$#" -eq 2 ] || exit 2
  set_mode "$2"
  exit $?
fi
[ "$#" -eq 0 ] || exit 2
mode=$(read_mode)
system_snapshot
render_summary
process_snapshot
render_processes
render_options
