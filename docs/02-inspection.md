# 02 巡检计划

适用：单台 Ubuntu 22.04 服务器（2 核 / 2G 内存 / 40G 盘，与本仓库靶机同型）。
阈值与 `checks/targets.yaml` 对齐：容量 warn 85% / crit 95%，服务重启 ≥3 次判 FAIL。
除「定时执行」一节外全部只读；该节涉及的写入仅建日志目录与装 crontab，已在正文标注。

基线（2026-11-25 真机实测）：`/` 用量 13%，`/dev/shm` 0%，available 1260MB，
load1 0.00，时间同步 yes，`/var/log` 19MB（其中 journal 17MB）。

## 日检（6 项）

### D1 磁盘容量
- 命令：`bash scripts/disk-check.sh`
- 正常：各挂载点 Use% < 85%，inode < 85%
- 异常：≥85% 转 03 §1

### D2 内存与 OOM
- 命令：`free -m`；`dmesg -T | grep -i 'out of memory' | tail -n 3`
- 正常：available > 300MB，OOM 无输出
- 异常：转 03 §5

### D3 CPU 与负载
- 命令：`uptime`
- 正常：load1 < 4.0（2 核 × 2）
- 异常：转 03 §4

### D4 端口
- 命令：`bash scripts/port-check.sh`
- 正常：22 监听、8081 空闲，退出码 0
- 异常：转 03 §3

### D5 服务
- 命令：`bash scripts/service-check.sh`
- 正常：全部 OK，退出码 0（演练期 crash-loop FAIL 属预期）
- 异常：转 03 §2

### D6 时间同步
- 命令：`timedatectl`
- 正常：`System clock synchronized: yes`，`NTP service: active`
- 异常：转 03 §6

## 周检（3 项）

### W1 容器与镜像
- 命令：`docker compose ps`；`docker system df`
- 正常：三容器状态与编排一致（crash-loop Restarting 为演练态），可回收 0B
- 异常：转 03 §2

### W2 日志错误
- 命令：`journalctl -p err -b --no-pager | tail -n 20`
- 正常：本周无新增重复报错（同一条目 ≤5 次）
- 异常：转 03 §2 或 §4

### W3 登录与容量趋势
- 命令：`last -n 10`；`df -h /`
- 正常：仅本人来源 IP，周环比涨幅 < 5%
- 异常：转 03 §1

## 月检（2 项）

### M1 大文件
- 命令：`du -xh --max-depth=1 /var/log | sort -h | tail -n 5`
- 正常：`/var/log` < 500MB
- 异常：转 03 §1

### M2 运行时长与内核
- 命令：`uptime`；`uname -r`
- 正常：连续运行 ≥30 天，内核版本未变
- 异常：转 03 §2，并记录变更时间

## 定时执行（只读模板）

```cron
# 先执行 mkdir -p /var/log/ops-runbook（本节唯一写操作）
0 7 * * * cd /root/ops-runbook && bash scripts/disk-check.sh >> /var/log/ops-runbook/disk.log 2>&1
0 7 * * * cd /root/ops-runbook && bash scripts/service-check.sh >> /var/log/ops-runbook/service.log 2>&1
*/30 * * * * cd /root/ops-runbook && bash scripts/port-check.sh >> /var/log/ops-runbook/port.log 2>&1
```

- 脚本退出码非 0 时，cron 依赖本机 MTA 发信；无 MTA 时直接看日志末尾的 `[FAIL]` / `[WARN]` 行。
- 日志轮转用 `logrotate` 自行配置，本仓库不代管。

## 记录

- 日检异常按 `docs/04-incident-report.md` 模板登记，附 `inspect.sh` 全量输出。
- 脚本改动后重跑 A1–A3（见 README §8），通过再提交。
