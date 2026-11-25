# CHANGELOG

格式：Keep a Changelog 精简版；仓库未发布，无远端与版本标签，日期为真实提交日期。

## [Unreleased]
### 待验证
- A6 Windows 实跑、A7-b 他人按 README 独立操作，待外部条件。

## [0.5.0] - 2026-11-25
### Added
- `docker-compose.yml`：disk-full（64M tmpfs）、port-conflict（8081）、crash-loop 三靶机，镜像固定 tag。
- `docs/02-inspection.md` 日检 6 / 周检 3 / 月检 2；`docs/03-troubleshooting.md` 六类故障六段式。
- `README.md`：快速开始、脚本参考、症状索引、A1–A9 自检、已知限制。
### Fixed
- proc 后端无 counter 时误报 WARN，改为只判存活，并补 4 用例自测。
- systemctl/journalctl/docker inspect 加 2–3 秒 timeout；journalctl 加 `-q`，service-check 降到 0.05 秒。

## [0.4.0] - 2026-11-24
### Added
- `docs/01-quickstart.md` 六项交付清单与整体回滚；`docs/04-incident-report.md` 模板与脱敏示例。

## [0.3.0] - 2026-11-24
### Added
- `scripts/service-check.sh` 三后端；`windows/inspect.ps1` 六项等价巡检。

## [0.2.0] - 2026-11-24
### Added
- `scripts/inspect.sh` 唯一入口与汇总；`scripts/port-check.sh` 监听/空闲双判定与降级提示。
### Fixed
- awk `print` 拼接在 gawk 5.1 报错，改 `printf` 三列输出。
- `pipefail` 下 lsof 无结果会中断脚本，补 `|| true` 走降级。

## [0.1.0] - 2026-11-24
### Added
- `checks/targets.yaml` 四块配置；`scripts/disk-check.sh` 容量 + inode 双检查。
### Changed
- 参数错误统一退出码 64，不与巡检状态码混用。
### Fixed
- 子脚本缺执行位致 Permission denied，改 `bash` 显式调用并 `chmod +x`。
