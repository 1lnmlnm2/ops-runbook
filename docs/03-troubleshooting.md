# 03 故障处置手册

总则：
- 诊断命令全部只读；带写入的动作（重启、删除、改配置）逐条标注，执行前先确认对象。
- 脚本参数速查：`inspect.sh --only disk|port|service|all`；`disk-check.sh --warn N --crit N --yaml PATH`；
  `service-check.sh --yaml PATH`；`port-check.sh --yaml PATH`；任意脚本 `--help` 看用法。
- 本手册禁止递归删除整目录；删文件一律 `rm -f <完整路径>`，删前先 `ls -l` 确认。

## §1 磁盘写满

### 现象
`disk-check.sh` 报 `[FAIL] 容量 ... ≥95%`，退出码 2；`df -h` 对应挂载点 Use% 飘红；
写入类命令报 `No space left on device`。
小容量挂载点（`/dev/shm`、`/run`、`/tmp`）最容易漏看：`du -x` 不跨挂载点，根盘 top10 里永远看不到它们。

### 影响
日志写不进、容器无法落盘、数据库可能拒绝写入；`/dev/shm` 满还会让共享内存程序崩溃。

### 排查
```bash
bash scripts/disk-check.sh --warn 85 --crit 95
df -P -h
du -sh /dev/shm /run /tmp 2>/dev/null          # 先看小容量挂载，du -x 不跨挂载点
du -x -h --max-depth=1 /dev/shm                # 演练时 /dev/shm 是重点
du -xh --max-depth=1 / | sort -h | tail -n 10  # 再看根盘
docker system df                               # 镜像/容器/卷各占多少
```

### 处置
1. 按 `du` 结果定位到具体目录，确认文件用途后删除单个文件：`ls -l /path/file` → `rm -f /path/file`。
2. 日志类优先收缩而不是删：`journalctl --vacuum-size=100M`。
3. 容器类：`docker image prune`（只清悬空镜像）；演练环境清理见 §7。
4. 仍不够则报项目方扩容，不要动分区表。

### 验证
`bash scripts/disk-check.sh; echo rc=$?` → Use% < 85%、rc=0；`df -h` 复查。

### 预防
日检 D1 每日跑一次（见 02）；`/var/log` 配 logrotate；`/dev/shm` 只放临时数据，用完即删。

## §2 服务起不来 / crash-loop

### 现象
`service-check.sh` 报 `[FAIL]`（重启 ≥3 次或进程不在）；`docker compose ps` 显示 `Restarting`；
`systemctl status` 显示 `failed`。

### 影响
对应功能整体不可用；crash-loop 还会持续占 CPU、刷日志、拖慢磁盘。

### 排查
先查 `checks/targets.yaml` 里该服务的 `type`，再按后端选命令；入口统一是 `bash scripts/service-check.sh`。
- `type: systemd`：`systemctl status <单元> --no-pager`；`journalctl -u <单元> -n 50 -q`
- `type: docker`：`docker inspect -f '{{.State.Status}} {{.RestartCount}}' <容器名>`；
  `docker logs --tail 30 <容器名>`
- `type: proc`：`pgrep -a <进程名>`；`ps -o pid,ppid,stat,etime,cmd -p <pid>`

### 处置
1. 先读日志定位第一处报错，别急着重启。
2. 配置/编排类问题：改 `docker-compose.yml` 或 unit 文件后 `docker compose up -d <服务>`。
3. 演练靶机（crash-loop）属预期故障，精确停掉扰动源：`docker compose stop crash-loop port-conflict`
   （保留 web-ok，不要整组 down）。
4. 业务容器被 `restart: always` 反复拉起时，先 `docker update --restart=no <容器>` 止血，再修根因。
5. 彻底清理演练环境见 §7，日常处置不要用。

### 验证
1. 间隔 60 秒读两次 `docker inspect -f '{{.RestartCount}}' <容器名>`，数值不变即已稳定。
2. `docker compose ps` 显示该容器 `Exited`，不再 `Restarting`。
3. 此处**不要求** `service-check.sh` 返回 rc=0：crash-loop 是期望运行的服务，被停后必然 FAIL。
4. 要让巡检回到 0 属收尾动作：`docker compose down` 后重建（计数归零），日常单故障处置不要做。

### 预防
关键服务配健康检查与告警；`restart: always` 只用于必须自愈的容器，不当作修复手段。

## §3 端口被占

### 现象
`port-check.sh` 对「期望空闲」端口报 `[WARN] 被占用` 并打印占用进程，退出码 1；
业务起不来且日志提示 `address already in use`。

### 影响
新服务无法绑定端口；若是旧进程残留，还可能把流量导到错误后端。

### 排查
```bash
bash scripts/port-check.sh
ss -lntp | grep ':8081'
# 非 root 看不到进程名时：
lsof -i :8081 || echo "需 root 查看: sudo ss -lntp | grep :8081"
```

### 处置

> **注意**：若 §2 已执行 `docker compose stop crash-loop port-conflict`，8081 已释放，直接跳到验证，不要以为漏了一处故障。

1. 先确认占用者：`docker-proxy` 说明是某个容器的端口映射，`ps -fp <pid>` 看命令行。
2. 容器占用：`docker compose stop port-conflict`（只停这一个）。
3. 系统进程占用：`systemctl stop <unit>`，不要对未知进程直接 `kill -9`。
4. 端口清单变更同步写回 `checks/targets.yaml`，否则下次巡检仍误报。

### 验证
`bash scripts/port-check.sh; echo rc=$?` → 目标端口显示空闲。
若做过整组停止，8080 会转 FAIL、8081 转 OK，属预期状态变化，不是新故障（见 §7）。

### 预防
上线前用 `port-check.sh` 预检；端口分配表进 `targets.yaml` 统一管理。

## §4 CPU 飙高

### 现象
`uptime` 的 load1 > 4.0（2 核机型），`top` 顶部进程长期占满单核；
SSH 变慢、巡检脚本耗时明显上升。

### 影响
响应延迟、请求超时；持续高负载会掩盖真实故障（例如把超时误判为网络问题）。

### 排查
```bash
uptime
top -b -n1 | head -15
ps -eo pid,pcpu,pmem,cmd --sort=-pcpu | head -n 10
docker stats --no-stream
```

### 处置
1. 按 `ps` 结果定位进程：若是 crash-loop 重启风暴，转 §2 处理。
2. 业务容器限核：compose 里加 `cpus: "1.0"` 后 `up -d`。
3. 一次性批处理任务错峰，或 `nice -n 10` 降优先级。
4. 找不到来源时用 `pidstat`/`perf` 需另装工具，本仓库不预装（装前报项目方）。

### 验证
load1 回落并稳定 < 4.0 至少 5 分钟；`bash scripts/inspect.sh --only service` 耗时回落到 0.1 秒级。

### 预防
容器设 `cpus`/`mem_limit`；周检 W2 关注重复报错；月度记录负载基线。

## §5 内存 OOM

### 现象
`free -m` 的 available < 300MB；`dmesg` 出现 `Out of memory: Killed process`；
容器 `ExitCode 137`、`OOMKilled=true`。

### 影响
进程被内核杀死，表现为「服务莫名重启」；反复 OOM 会形成重启循环。

### 排查
```bash
free -m
dmesg -T | grep -i 'out of memory' | tail -n 5
docker inspect -f '{{.State.OOMKilled}} {{.State.ExitCode}}' <容器名>
docker stats --no-stream
```

### 处置
1. 先停掉最大占用者（`docker compose stop <服务>`），保留现场再查。
2. 给容器加 `mem_limit`（compose 内）后 `up -d`，避免单容器吃满。
3. 加 swap 属于系统级变更，须项目方批准，本仓库不提供脚本。
4. 若是 Java/Node 堆上限问题，调应用参数而不是加内存。

### 验证
available 回升到 300MB 以上；`docker inspect` 的 `OOMKilled` 不再变 true；`service-check.sh` rc=0。

### 预防
按机型给容器设内存上限；周检看 `docker stats` 峰值；压测后再上线。

## §6 时间不同步

### 现象
`timedatectl` 显示 `System clock synchronized: no`，或 `NTP service: inactive`；
日志时间戳与本地时间偏差，跨机排查时对不上。

### 影响
日志排序错乱、证书校验失败、定时任务错点触发；监控告警时间不可信。

### 排查
```bash
timedatectl
timedatectl show-timesync --all | head -n 10
journalctl -u systemd-timesyncd -n 20 -q
```

### 处置
1. `systemctl restart systemd-timesyncd` 重启同步服务。
2. 仍不同步时确认 UDP 123 出站未被安全组拦截（本机 `ss -lunp | grep :123`）。
3. 时区不对（非同步问题）：`timedatectl set-timezone Asia/Shanghai`，改前确认业务约定。
4. 禁止手工 `date -s` 硬改时间，会破坏日志与证书链。

### 验证
`timedatectl` 的 synchronized 变 yes、NTP active；隔 5 分钟复查一次偏移。

### 预防
日检 D6 每天看一眼；云主机默认已启用 timesyncd，迁移后重点检查。

## §7 彻底清理演练环境

仅收工或换机时执行，日常单故障处置不要用它：
```bash
docker compose down -v
docker compose ps
```
全停后的预期变化：`port-check` 中 8080 报 FAIL（web-ok 也停了）、8081 转 OK；
这不是新故障，重新演练用 `docker compose up -d`。`down -v` 会删容器与网络，不删宿主文件。
