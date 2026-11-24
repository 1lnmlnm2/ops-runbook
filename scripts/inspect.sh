#!/usr/bin/env bash
# inspect.sh —— 唯一对外入口：按 --only 顺序调用三个子脚本并原样汇总，本身不做任何阈值判断。
# 退出码取子脚本最大级别：0=全部 OK 1=有 WARN 2=有 FAIL 64=参数错误。
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ONLY="all"
RC=0
OUT=""

usage() {
  printf '%s\n' \
    "用法: inspect.sh [--only disk|service|port|all] [--help]" \
    "  --only X   只跑一路：disk（磁盘）/ service（服务）/ port（端口）/ all（全部，默认）" \
    "退出码: 0 全部 OK / 1 有 WARN / 2 有 FAIL / 64 参数错误"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --help) usage; exit 0 ;;
    --only)
      if [ $# -lt 2 ]; then
        echo "参数 --only 缺少取值（--help 查看用法）" >&2
        exit 64
      fi
      ONLY=$2
      shift 2
      ;;
    *) echo "未知参数: $1（--help 查看用法）" >&2; exit 64 ;;
  esac
done

case "$ONLY" in disk|service|port|all) ;; *)
  echo "--only 只接受 disk|service|port|all，收到: $ONLY" >&2
  exit 64
  ;;
esac

# 单独跑一个子脚本：保留其原始输出，同时把退出码抬到本次巡检的最高级别
run_one() {
  local name=$1 out rc
  if out="$(bash "$SCRIPT_DIR/$name")"; then rc=0; else rc=$?; fi
  printf '%s\n' "$out"
  OUT="${OUT}${out}"$'\n'
  if [ "$rc" -ge 2 ]; then
    RC=2
  elif [ "$rc" -ge 1 ] && [ "$RC" -lt 1 ]; then
    RC=1
  fi
}

printf '# 巡检开始 %s\n' "$(date '+%F %T')"
if [ "$ONLY" = "all" ]; then
  run_one disk-check.sh
  run_one service-check.sh
  run_one port-check.sh
else
  case "$ONLY" in
    disk) run_one disk-check.sh ;;
    service) run_one service-check.sh ;;
    port) run_one port-check.sh ;;
  esac
fi

OKS="$(printf '%s' "$OUT" | grep -c '^\[OK\]' || true)"
WARNS="$(printf '%s' "$OUT" | grep -c '^\[WARN\]' || true)"
FAILS="$(printf '%s' "$OUT" | grep -c '^\[FAIL\]' || true)"
printf '# 汇总 %s: OK %s / WARN %s / FAIL %s ; 退出码 %s\n' \
  "$(date '+%F %T')" "$OKS" "$WARNS" "$FAILS" "$RC"
exit "$RC"
