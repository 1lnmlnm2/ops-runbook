#!/usr/bin/env bash
# disk-check.sh —— 只读磁盘体检：容量 + inode 使用率，越线时列该分区一级目录 top5。
# 不清理、不删除、不改挂载。退出码 0=OK 1=WARN 2=FAIL 64=参数错误。
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
YAML="${TARGETS_YAML:-$SCRIPT_DIR/../checks/targets.yaml}"
WARN=""; CRIT=""; RC=0
usage() {
  printf '%s\n' \
    "用法: disk-check.sh [--warn N] [--crit N] [--yaml PATH] [--help]" \
    "  --warn/--crit 覆盖阈值，默认取 targets.yaml 的 85/95（仅自测用，验收跑默认值）" \
    "  --yaml P      配置路径，默认 ../checks/targets.yaml" \
    "退出码: 0 全部 OK / 1 有 WARN / 2 有 FAIL / 64 参数错误"
}
while [ $# -gt 0 ]; do
  case "$1" in
    --help) usage; exit 0 ;;
    --warn|--crit|--yaml)
      [ $# -ge 2 ] || { echo "参数 $1 缺少取值（--help 查看用法）" >&2; exit 64; }
      case "$1" in
        --warn) WARN=$2 ;;
        --crit) CRIT=$2 ;;
        --yaml) YAML=$2 ;;
      esac
      shift 2 ;;
    *) echo "未知参数: $1（--help 查看用法）" >&2; exit 64 ;;
  esac
done

[ -f "$YAML" ] || { printf '[FAIL] 配置 targets.yaml: 未找到 %s (需要目标文件)\n' "$YAML"; exit 2; }
[ -n "$WARN" ] || WARN="$(awk '$1=="warn:"{print $2; exit}' "$YAML")"
[ -n "$CRIT" ] || CRIT="$(awk '$1=="crit:"{print $2; exit}' "$YAML")"
WARN="${WARN:-85}"; CRIT="${CRIT:-95}"
case "$WARN$CRIT" in *[!0-9]*) echo "阈值必须是整数：warn=$WARN crit=$CRIT" >&2; exit 64 ;; esac
[ "$WARN" -le "$CRIT" ] || { echo "warn 不能大于 crit（$WARN > $CRIT）" >&2; exit 64; }

# 逐分区取百分比；越线才跑 du 列一级目录，避免巡检本身拖慢机器
check_df() {
  local mode=$1 label=$2 dfout fs blocks used avail pct mnt cap st
  dfout="$(df -P $mode 2>/dev/null | tail -n +2 || true)"
  while read -r fs blocks used avail pct mnt; do
    # 跳过 docker overlay/rootfs 挂载：与宿主同盘、随容器重建换名，不是独立分区
    case "$mnt" in /var/lib/docker/*) continue ;; esac
    cap=${pct%\%}
    case "$cap" in ''|*[!0-9]*) continue ;; esac
    if [ "$cap" -ge "$CRIT" ]; then st=FAIL; RC=2
    elif [ "$cap" -ge "$WARN" ]; then st=WARN; [ "$RC" -ge 1 ] || RC=1
    else st=OK; fi
    printf '[%s] %s %s: %s%% (warn %s%% / crit %s%%)\n' \
      "$st" "$label" "$mnt" "$cap" "$WARN" "$CRIT"
    [ "$cap" -lt "$WARN" ] || {
      du -x -h --max-depth=1 "$mnt" 2>/dev/null | sort -rh | head -5 | sed 's/^/    /'
    }
  done <<< "$dfout"
}

check_df "" "容量"
check_df "-i" "inode"
exit "$RC"
