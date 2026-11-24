# 01 · 新机交付 30 分钟清单

给实施人员用：一台空的 Ubuntu 22.04（systemd）服务器到手后，按本清单 30 分钟内完成基线初始化，后续巡检才有基线可比。

> 预期输出只写关键字段原文，不是整屏截图；实际回填以 A7-a 冷启动自测为准。

## 前置条件

- 有 root 或可 sudo 的账号。以下命令默认在 root shell 执行，非 root 逐条前加 `sudo`。
- 系统为 Ubuntu 22.04 LTS + systemd。容器环境（PID1 不是 systemd）只能标注跳过，不能硬改。
- 已能 SSH 登录。`/data` 是业务数据盘占位名，实际盘符按现场替换，不要照抄设备名。

## 1. 主机名（3 分钟）

```
hostnamectl set-hostname ops-app-01
hostnamectl status | grep 'Static hostname'
```

- 预期输出：` Static hostname: ops-app-01`
- 不通过怎么办：仍是旧名 → `cat /etc/hostname` 看是否写入；无 systemd → 跳过并记录“宿主机侧改名”。

## 2. 时区与校时（4 分钟）

```
timedatectl set-timezone Asia/Shanghai
timedatectl | grep -E 'Time zone|synchronized'
```

- 预期输出两行：`Time zone: Asia/Shanghai (CST, +0800)`、`System clock synchronized: yes`
- 不通过怎么办：`synchronized: no` → `systemctl status systemd-timesyncd` 看 NTP 是否在跑；云主机常由宿主校时，记录“宿主校时”即可，不额外装 chrony。

## 3. 运维账号与 sudo（5 分钟）

```
useradd -m -s /bin/bash ops
printf 'ops ALL=(ALL) ALL\n' > /etc/sudoers.d/90-ops
chmod 440 /etc/sudoers.d/90-ops
visudo -c
```

- 预期输出：`/etc/sudoers: parsed OK`、`/etc/sudoers.d/90-ops: parsed OK`
- 不通过怎么办：`visudo -c` 报语法错误 → 立刻 `rm -f /etc/sudoers.d/90-ops` 重写；禁止直接编辑 `/etc/sudoers` 主文件。

## 4. 防火墙策略（5 分钟）

```
ufw default deny incoming
ufw allow 22/tcp
ufw --force enable
ufw status | grep -E 'Status|22/tcp'
```

- 预期输出：`Status: active` 与 `22/tcp ALLOW Anywhere`
- 不通过怎么办：启用后 SSH 断开 → 用云控制台登录后 `ufw disable`；云厂商安全组是第二层，两侧放行规则要一致。

## 5. 挂载与容量确认（7 分钟）

```
findmnt -T /data
df -P -h /data | tail -n 1
```

- 预期输出：`/data` 对应的设备与文件系统（如 `/dev/vdb1 ext4`）；`/dev/vdb1 98G 5.2G 88G 6% /data`
- 不通过怎么办：`findmnt` 报 not mounted → 先核对 `/etc/fstab` 条目再挂载；使用率 >85% → 交付前扩容或迁移数据，不要带着高水位上线。

## 6. 日志轮转基线（6 分钟）

```
logrotate --debug /etc/logrotate.conf 2>&1 | grep -c 'error'
ls /etc/logrotate.d/ | head -n 5
```

- 预期输出：`0`；以及 `rsyslog` 等配置文件名
- 不通过怎么办：计数 >0 → 按调试输出定位到具体配置文件改错；`/etc/logrotate.d` 不存在 → 记录“该镜像未装 logrotate”，交付记录里写明。

## 回滚（整段复制，逐条可单独执行）

```
ufw --force disable
rm -f /etc/sudoers.d/90-ops
userdel -r ops
timedatectl set-timezone UTC
hostnamectl set-hostname localhost
```

回滚只撤本清单新增的三处变更（防火墙、sudo 文件、ops 账号），主机名与时区恢复默认值；`/data` 与日志轮转未改系统文件，无需回滚。`userdel -r` 会连 `/home/ops` 一起删除，执行前确认该账号里没有交付数据。
