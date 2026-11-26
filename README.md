# ops-runbook

## 1. 定位

一套「交付即用」的单机运维手册 + 只读巡检脚本，面向 Ubuntu 22.04 应用服务器。
目标：接手一台机器后 10 分钟内完成体检，出故障时按手册定位，不靠人肉记忆。
边界：只管一台机、只做只读诊断；不做编排平台、不做监控系统、不装 Agent。

## 2. 目录结构

| 路径 | 作用 |
| --- | --- |
| [checks/targets.yaml](checks/targets.yaml) | 巡检目标与阈值（服务、端口、磁盘） |
| [scripts/disk-check.sh](scripts/disk-check.sh) | 容量与 inode 体检，越线列一级目录 top5 |
| [scripts/port-check.sh](scripts/port-check.sh) | 端口监听/占用核对 |
| [scripts/service-check.sh](scripts/service-check.sh) | 三后端服务状态（systemd / docker / proc） |
| [scripts/inspect.sh](scripts/inspect.sh) | 巡检入口，汇总 OK/WARN/FAIL 与退出码 |
| [windows/inspect.ps1](windows/inspect.ps1) | Windows 侧同类巡检（六类：CPU/内存/磁盘/服务/端口/错误日志，输出行数随目标数变化） |
| [docker-compose.yml](docker-compose.yml) | 正常 web-ok（8080）+ 端口冲突 / crash-loop 靶机 |
| [docs/01-quickstart.md](docs/01-quickstart.md) | 六步交付清单与整体回滚 |
| [docs/02-inspection.md](docs/02-inspection.md) | 日检 6 / 周检 3 / 月检 2 |
| [docs/03-troubleshooting.md](docs/03-troubleshooting.md) | 六类故障六段式处置 |
| [docs/04-incident-report.md](docs/04-incident-report.md) | 故障记录模板与脱敏示例 |
| [CHANGELOG.md](CHANGELOG.md) | 版本、已修问题、待验证项 |

## 3. 环境要求

- Ubuntu 22.04 LTS，systemd 为 PID1，2 核 / 2G 内存 / 40G 盘起。
- Docker Engine 24+，Compose v2 插件（`docker compose` 子命令）。
- 依赖命令：`bash awk df du ss docker systemctl journalctl pgrep timeout`，均为系统自带。
- 不需要 root 才能读的检查尽量少：`ss -lntp` 看进程名需 root，非 root 走 `lsof` 降级。

## 4. 快速开始

```bash
git clone ops-runbook.bundle ops-runbook && cd ops-runbook
docker compose up -d
bash scripts/inspect.sh
```

第三条是总入口：依次跑磁盘、服务、端口，末尾打印 `# 汇总 ... 退出码 N`。

## 5. 故障演练

`docker compose up -d` 拉起 1 个正常服务 + 2 个故障靶机，故障态即演练环境：

| 靶机 | 制造的问题 | 期望巡检结果 |
| --- | --- | --- |
| `web-ok` | nginx 正常监听宿主 8080 | `port-check` 对 8080 报 OK |
| `port-conflict` | nginx 占用宿主 8081 | `port-check` 对 8081 报 WARN |
| `crash-loop` | 启动即退出、`restart: always` | `service-check` 报 FAIL，重启次数 ≥3 |

磁盘项用宿主 `/dev/shm` 复现：按总量的 96% 填 `dd if=/dev/zero of=/dev/shm/fill bs=1M count=N`，
验完 `rm -f /dev/shm/fill`（注意是 `rm -f` 单文件，不是递归删除）。
整体回收：`docker compose down -v`。

## 6. 脚本参考

| 脚本 | 常用参数 | 说明 |
| --- | --- | --- |
| `disk-check.sh` | `--warn N --crit N --yaml PATH` | 默认阈值取 targets.yaml 的 85/95 |
| `port-check.sh` | `--yaml PATH` | 按 targets.yaml 的 ports 逐条核对 |
| `service-check.sh` | `--yaml PATH` | systemd / docker / proc 三后端 |
| `inspect.sh` | `--only disk\|port\|service\|all` | 只跑指定子项，默认 all |

退出码统一：`0` 全 OK，`1` 有 WARN，`2` 有 FAIL，`64` 参数错误。

真实输出示例（2026-11-25 某次运行；pid、重启次数等为示例值，重跑会变）：

```
[OK] 容量 /: 13% (warn 85% / crit 95%)
[OK] 容量 /dev/shm: 0% (warn 85% / crit 95%)
...
[OK] 监听 8080: 已监听 users:(("docker-proxy",pid=19537,fd=8))
[FAIL] crash-loop     docker   restarting, 重启 28 次 ≥3
[WARN] 空闲 8081: 被占用 users:(("docker-proxy",pid=11699,fd=8))
# 汇总 2026-11-25 10:55:06: OK 14 / WARN 1 / FAIL 1 ; 退出码 2
```

## 7. 症状索引

| 症状 | 先跑 | 再看 |
| --- | --- | --- |
| 写文件报 No space left | `bash scripts/disk-check.sh` | 03 §1 |
| 服务起不来 / 反复重启 | `bash scripts/service-check.sh` | 03 §2 |
| 端口被占、起服务失败 | `bash scripts/port-check.sh` | 03 §3 |
| 机器卡、SSH 慢 | `uptime`、`top -b -n1` | 03 §4 |
| 进程莫名被杀 | `free -m`、`dmesg -T \| grep -i oom` | 03 §5 |
| 日志时间对不上 | `timedatectl` | 03 §6 |

## 8. 验收自检（A1–A9 对应动作）

| 项 | 动作 | 期望 |
| --- | --- | --- |
| A1 | `docker compose config`；`up -d`；`ps` | rc=0，三容器状态符合编排 |
| A2 | 四个脚本分别 `--help` 与无参运行 | 均可独立执行，无报错 |
| A3 | 按 §5 注入三类故障 | 磁盘 FAIL、端口 WARN、服务 FAIL（重启 ≥3） |
| A4 | `touch /tmp/marker` → 连跑三次 `inspect.sh` → `find /tmp /var/tmp -newer /tmp/marker` | 输出为空 |
| A5 | `--warn 1` 造 WARN；不存在容器造 FAIL；坏参数看 64 | 退出码符合 §6 |
| A6 | Windows 上 `pwsh -File windows\inspect.ps1` | 六类检查，本机 9 行输出，退出码 0/1/2 |
| A7-a | `env -i bash --noprofile --norc` 后按 03 恢复三故障 | 步骤可复现，无隐式依赖 |
| A7-b | 他人只按 README 操作 | 能独立起服务并跑通巡检 |
| A8 | `grep -oE '\]\([^)]+' README.md` 逐个核对 | 相对链接均存在 |
| A9 | `git log --oneline \| wc -l` | ≥8 次提交，bundle 克隆后数量一致 |

## 9. 已知限制

- 已发布至 GitHub（1lnmlnm2/ops-runbook），可直接 `git clone`；`ops-runbook.bundle` 仅作离线备份。
- `windows/inspect.ps1` 已在 Windows 实机（PowerShell 7.6.4）跑通：rc=0、约 5 秒、六类检查共 9 行输出，与 Linux 版同构。
- `inspect.sh` 在真机实测 0.11 秒；曾出现的 22.9 秒无法复现，已对外部命令加 2–3 秒超时兜底。
  测量方法：用 `/usr/bin/time -f '%e'` 分别包住全量与单条命令，各连跑 3 次，单条均 <0.05 秒。
- `disk-check` 已过滤 `/var/lib/docker/**` 的 overlay/rootfs 挂载（挂载点 7→5）；
  `/dev/shm` 等 tmpfs 仍纳入，小容量卷风险真实。
- proc 后端未配 counter（或 counter 文件不存在）时只判进程存活，不给 WARN。
- 2 核机型 load 阈值按 4.0 计，换机型需同步改 docs/02 的 D3。
- 读者基线：需会 cd/ls/df/du/ss 等基础命令，不面向零基础读者；A7-b 走查人为计科在读生，未覆盖零基础人群。

## 10. 版本与变更

- v0.1：9 个文件骨架（targets、四脚本、Windows、01/04、CHANGELOG）。
- v0.2：新增 compose 靶机、02 巡检计划、03 故障手册、README；修复 proc 计数误报 WARN，外部命令加超时。
- v0.3：compose 换 web-ok（8080）、disk-check 过滤 overlay 噪声、targets 补 8080、删除 origin。
- 详细条目与待验证项见 `CHANGELOG.md`。
