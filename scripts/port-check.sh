#!/usr/bin/env bash
# port-check.sh —— 只读端口核对：期望监听的必须 LISTEN，期望空闲的不能被任何进程占用。
# 不 kill、不改防火墙。退出码 0=OK 1=期望空闲被占 2=期望监听没在听 64=参数错误。
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
YAML="${TARGETS_YAML:-$SCRIPT_DIR/../checks/targets.yaml}"
RC=0
usage() {
  printf '%s\n' "用法: port-check.sh [--yaml PATH] [--help]" \
    "  --yaml P  配置路径，默认 ../checks/targets.yaml" \
    "退出码: 0 全部 OK / 1 期望空闲被占 / 2 期望监听没在听 / 64 参数错误"
}
while [ $# -gt 0 ]; do
  case "$1" in
    --help) usage; exit 0 ;;
    --yaml)
      [ $# -ge 2 ] || { echo "参数 --yaml 缺少取值（--help 查看用法）" >&2; exit 64; }
      YAML=$2; shift 2 ;;
    *) echo "未知参数: $1（--help 查看用法）" >&2; exit 64 ;;
  esac
done
[ -f "$YAML" ] || { printf '[FAIL] 配置 targets.yaml: 未找到 %s (需要目标文件)\n' "$YAML"; exit 2; }
command -v ss >/dev/null 2>&1 || { printf '[FAIL] 监听表: ss 不可用 (需要 iproute2)\n'; exit 2; }
SS="$(ss -lntp 2>/dev/null || true)"
ENTRIES="$(awk '
  function flush() { if (p!="") printf "%s|%s|%s\n", p, w, s }
  /^[a-z_]+:/ { flush(); sec=$1; sub(":","",sec); p=""; next }
  sec=="ports" && $1=="-" && $2=="port:" { flush(); p=$3; w=""; s=""; next }
  sec=="ports" && $1=="want:" { w=$2; next }
  sec=="ports" && $1=="service:" { s=$2; next }
  END { if (sec=="ports") flush() }
' "$YAML")"
[ -n "$ENTRIES" ] || { printf '[FAIL] 配置 ports: 未解析到任何端口 (检查 targets.yaml)\n'; exit 2; }
while IFS='|' read -r port want svc; do
  [ -n "$port" ] || continue
  line="$(printf '%s\n' "$SS" | awk -v p=":$port" '$1=="LISTEN" && $4 ~ (p "$") {print; exit}')"
  proc="$(printf '%s' "$line" | awk '{$1=$2=$3=$4=$5=""; sub(/^ +/,""); print}')"
  if [ -z "$proc" ] && [ -n "$line" ]; then
    command -v lsof >/dev/null &&
      proc="$(lsof -i :"$port" 2>/dev/null | awk 'NR>1{print $1;exit}' || true)"
    [ -n "$proc" ] || proc="需 root 查看: sudo ss -lntp | grep :$port"
  fi
  if [ "$want" = "free" ] && [ -n "$line" ]; then
    printf '[WARN] 空闲 %s: 被占用 %s (期望空闲/%s)\n' "$port" "$proc" "$svc"
    [ "$RC" -ge 1 ] || RC=1
  elif [ "$want" = "free" ]; then
    printf '[OK] 空闲 %s: 未被占用 (期望空闲/%s)\n' "$port" "$svc"
  elif [ -n "$line" ]; then
    printf '[OK] 监听 %s: 已监听 %s (期望监听/%s)\n' "$port" "$proc" "$svc"
  else
    printf '[FAIL] 监听 %s: 未监听 (期望监听/%s)\n' "$port" "$svc"
    RC=2
  fi
done <<< "$ENTRIES"
exit "$RC"
