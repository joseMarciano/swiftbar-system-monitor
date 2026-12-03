#!/bin/bash
# <xbar.title>System Monitor</xbar.title>
# <xbar.desc>CPU and RAM for the local Mac</xbar.desc>
export LC_ALL=C

cpu='' used_kib='' total_kib=''

system_snapshot() {
  local snapshot bytes
  snapshot=$(top -l 2 -s 1 -n 0 2>/dev/null) || snapshot=''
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
    ram_text=$(awk -v used="$used_kib" -v total="$total_kib" \
      'BEGIN { printf "%.0f%%", 100*used/total }')
  fi
  printf 'CPU %s · RAM %s\n---\n' "$cpu_text" "$ram_text"
  if [ "$cpu_text" = '--' ]; then printf '%s\n' 'CPU indisponível'; fi
  if [ "$ram_text" = '--' ]; then printf '%s\n' 'RAM indisponível'; fi
}

system_snapshot
render_summary
