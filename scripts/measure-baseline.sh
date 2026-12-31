#!/usr/bin/env bash
# Surf baseline memory capture (Linux / Arch). Zero dependencies: bash + procps ps.
#
#   scripts/measure-baseline.sh            # table
#   scripts/measure-baseline.sh --json     # JSON, e.g. >> surf-baseline.jsonl
#   scripts/measure-baseline.sh --list     # also list every matched process
#
# Counts every Surf process for the current user: the Electron main process and its
# renderers, GPU, utility and zygote children, the AppImage runtime, and surf-backend.
# RSS is summed per process, so shared pages are counted once per process (same as
# adding up ps RSS). Run it with Surf open and settled, before Phase 1/3 changes.
set -euo pipefail

format=table
list=0
for arg in "$@"; do
  case "$arg" in
    --json) format=json ;;
    --list) list=1 ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

# An Electron app directory: a path component naming Surf (install dir, AppImage mount)
# or, for an extracted AppImage in e.g. squashfs-root, chrome-sandbox or
# resources/app.asar next to the binary. Keeps out the unrelated suckless "surf" in /usr/bin.
is_surf_dir() {
  local d=$1 part
  [[ -n $d ]] || return 1
  [[ -e $d/chrome-sandbox || -f $d/resources/app.asar ]] && return 0
  local IFS=/
  for part in $d; do
    case "$part" in
      surf|Surf|deta-surf|.mount_[Ss]urf*|Surf-*.AppImage|surf-linux*|Surf-linux*) return 0 ;;
    esac
  done
  return 1
}

uid=$(id -u)
declare -A ppid_of comm_of rss_of exe_of matched
pids=()
while read -r pid ppid rss comm; do
  ppid_of[$pid]=$ppid
  rss_of[$pid]=$rss
  comm_of[$pid]=$comm
  pids+=("$pid")
done < <(ps -u "$uid" -o pid=,ppid=,rss=,comm=)

for pid in "${pids[@]}"; do
  exe=$(readlink "/proc/$pid/exe" 2>/dev/null || true)
  exe="${exe% (deleted)}"
  exe_of[$pid]=$exe
  base=${exe##*/}
  dir=${exe%/*}
  comm=${comm_of[$pid]}
  if [[ $base == surf-backend* || $comm == surf-backend* ]]; then
    matched[$pid]=backend
  elif [[ $base =~ ^[Ss]urf.*\.AppImage$ || $comm =~ ^[Ss]urf.*\.AppIm ]]; then
    matched[$pid]=app
  elif [[ $exe == /opt/deta-surf/* || $exe == /opt/Surf/* || $exe == /opt/surf/* ]]; then
    matched[$pid]=app
  elif [[ $base =~ ^(desktop|[Ss]urf)$ ]] && is_surf_dir "$dir"; then
    matched[$pid]=app
  fi
done

# Pull in descendants (zygote, renderer, GPU, utility, crashpad) of matched processes.
changed=1
while (( changed )); do
  changed=0
  for pid in "${pids[@]}"; do
    [[ -n ${matched[$pid]:-} ]] && continue
    parent=${ppid_of[$pid]}
    if [[ -n ${matched[$parent]:-} ]]; then
      matched[$pid]=child
      changed=1
    fi
  done
done

total_rss=0 backend_rss=0 count=0 backend_count=0
rows=()
for pid in "${pids[@]}"; do
  kind=${matched[$pid]:-}
  [[ -n $kind ]] || continue
  rss=${rss_of[$pid]}
  count=$((count + 1))
  total_rss=$((total_rss + rss))
  if [[ $kind == backend ]]; then
    backend_rss=$((backend_rss + rss))
    backend_count=$((backend_count + 1))
  fi
  rows+=("$pid\t$rss\t$kind\t${comm_of[$pid]}")
done

# Electron version from the binary's sibling resources, best effort.
version=unknown
for pid in "${!matched[@]}"; do
  if [[ ${matched[$pid]} == app && -n ${exe_of[$pid]:-} ]]; then
    dir=$(dirname "${exe_of[$pid]}")
    if [[ -f $dir/version ]]; then version=$(cat "$dir/version"); break; fi
  fi
done

mib() { awk -v k="$1" 'BEGIN { printf "%.1f", k / 1024 }'; }
stamp=$(date -Iseconds)
host=$(uname -n)
kernel=$(uname -r)
session=${XDG_SESSION_TYPE:-unknown}

if [[ $format == json ]]; then
  printf '{"timestamp":"%s","host":"%s","os":"linux","kernel":"%s","session":"%s","electron":"%s",' \
    "$stamp" "$host" "$kernel" "$session" "$version"
  printf '"process_count":%d,"total_rss_kib":%d,"total_rss_mib":%s,' "$count" "$total_rss" "$(mib "$total_rss")"
  printf '"backend_process_count":%d,"backend_rss_kib":%d,"backend_rss_mib":%s}\n' \
    "$backend_count" "$backend_rss" "$(mib "$backend_rss")"
else
  echo "Surf baseline  $stamp  host=$host  kernel=$kernel  session=$session  electron=$version"
  printf '%-26s %12s %12s\n' "metric" "value" "MiB"
  printf '%-26s %12s %12s\n' "--------------------------" "------------" "------------"
  printf '%-26s %12d %12s\n' "process count" "$count" ""
  printf '%-26s %12d %12s\n' "total RSS (KiB)" "$total_rss" "$(mib "$total_rss")"
  printf '%-26s %12d %12s\n' "surf-backend processes" "$backend_count" ""
  printf '%-26s %12d %12s\n' "surf-backend RSS (KiB)" "$backend_rss" "$(mib "$backend_rss")"
  if (( count == 0 )); then
    echo "No Surf processes found for user $USER. Start Surf, let it settle, then run again."
  fi
fi

if (( list )) && (( ${#rows[@]} )); then
  echo
  printf '%8s %10s  %-8s %s\n' PID RSS_KiB KIND COMMAND
  printf '%b\n' "${rows[@]}" | sort -k2 -n -r | while IFS=$'\t' read -r p r k c; do
    printf '%8s %10s  %-8s %s\n' "$p" "$r" "$k" "$c"
  done
fi
