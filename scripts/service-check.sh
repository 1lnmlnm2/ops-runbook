#!/usr/bin/env bash
# service-check.sh —— 按 targets.yaml 的 type 分三种后端取状态：systemd / docker / proc。
# 只读，不 start/stop/restart。退出码 0=OK 1=WARN 2=FAIL 64=参数错误。
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
YAML="${TARGETS_YAML:-$SCRIPT_DIR/../checks/targets.yaml}"
LIMIT=3; RC=0
usage() {
  printf '%s\n' \
    "用法: service-check.sh [--yaml PATH] [--help]" \
    "  --yaml P   指定配置文件，默认 ../checks/targets.yaml" \
    "判据: 重启次数 ≥3 即 FAIL；proc 无 counter 时只判进程存活，不给 WARN" \
    "退出码: 0 全部 OK / 1 有 WARN / 2 有 FAIL / 64 参数错误"
}
emit() {  # $1 级别 $2 服务 $3 后端 $4 说明
  printf '[%s] %-14s %-8s %s\n' "$1" "$2" "$3" "$4"
  case "$1" in FAIL) RC=2 ;; WARN) [ "$RC" -ge 1 ] || RC=1 ;; esac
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
ENTRIES="$(awk '
  function flush() { if (n!="") printf "%s|%s|%s|%s|%s\n", n, t, g, pf, c }
  /^[a-z_]+:/ { flush(); sec=$1; sub(":","",sec); n=""; next }
  sec=="services" && $1=="-" && $2=="name:" { flush(); n=$3; t="";g="";pf="";c=""; next }
  sec=="services" && $1=="type:" { t=$2; next }
  sec=="services" && $1=="target:" { g=$2; next }
  sec=="services" && $1=="pidfile:" { pf=$2; next }
  sec=="services" && $1=="counter:" { c=$2; next }
  END { if (sec=="services") flush() }
' "$YAML")"
[ -n "$ENTRIES" ] || { printf '[FAIL] 配置 services: 未解析到任何服务 (检查 targets.yaml)\n'; exit 2; }

printf '%-7s %-14s %-8s %s\n' 状态 服务 后端 实测值
while IFS='|' read -r name type target pidfile counter; do
  [ -n "$name" ] || continue
  case "$type" in
    systemd)
      command -v systemctl >/dev/null || { emit FAIL "$name" systemd "无 systemctl"; continue; }
      st="$(timeout 2 systemctl is-active "$target" 2>/dev/null || true)"
      err="$(timeout 3 journalctl -u "$target" -n 20 -q | grep -Eci 'error|fail' || true)"
      if [ "$st" = active ]; then emit OK "$name" systemd "$st, 近20行 error/fail $err 条"
      else emit FAIL "$name" systemd "${st:-无输出}, 近20行 error/fail $err 条"; fi ;;
    docker)
      command -v docker >/dev/null 2>&1 || { emit FAIL "$name" docker "docker 不可用"; continue; }
      st="$(timeout 3 docker inspect -f '{{.State.Status}} {{.RestartCount}}' \
        "$target" 2>/dev/null || true)"
      [ -n "$st" ] || { emit FAIL "$name" docker "容器不存在"; continue; }
      status="${st%% *}"; rest="${st##* }"; case "$rest" in ''|*[!0-9]*) rest=0 ;; esac
      if [ "$status" = running ] && [ "$rest" -lt "$LIMIT" ]; then
        emit OK "$name" docker "running, 重启 $rest 次"
      elif [ "$rest" -ge "$LIMIT" ]; then emit FAIL "$name" docker "$status, 重启 $rest 次 ≥$LIMIT"
      else emit FAIL "$name" docker "$status, 期望 running"; fi ;;
    proc)
      pid=""
      if [ -n "$pidfile" ] && [ -r "$pidfile" ]; then pid="$(head -1 "$pidfile" | tr -cd 0-9)"; fi
      if [ -n "$pid" ]; then
        if [ -d "/proc/$pid" ]; then live=1; else live=0; fi
      elif pgrep -x "$target" >/dev/null 2>&1; then live=1
      else live=0; fi
      cnt=""
      if [ -n "$counter" ] && [ -r "$counter" ]; then cnt="$(head -1 "$counter" | tr -cd 0-9)"; fi
      if [ "$live" -eq 0 ]; then emit FAIL "$name" proc "进程不在"
      elif [ -n "$cnt" ] && [ "$cnt" -ge "$LIMIT" ]; then emit FAIL "$name" proc "重启 $cnt 次 ≥$LIMIT"
      elif [ -n "$cnt" ]; then emit OK "$name" proc "进程在, 重启 $cnt 次"
      else emit OK "$name" proc "进程在, 无计数按存活"; fi ;;
    *) emit FAIL "$name" "$type" "未知 type, 期望 systemd|docker|proc" ;;
  esac
done <<< "$ENTRIES"
exit "$RC"
