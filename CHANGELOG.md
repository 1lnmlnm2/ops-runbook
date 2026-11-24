# CHANGELOG

格式：Keep a Changelog 精简版。日期为本地仓库真实提交日期；仓库未发布，无远端、无版本标签。

## [Unreleased]

### 待验证
- 默认阈值 85/95 下的 WARN/FAIL 分支、systemd 与 docker 正常分支、A4 后半段、A6 Windows 实跑均未验证，待学生机就绪后补测。
- 尚未编写：docker-compose.yml、docs/02-inspection.md、docs/03-troubleshooting.md、README.md。

## [0.4.0] - 2026-11-24
### Added
- `docs/01-quickstart.md`：新机交付 30 分钟六项清单，含命令、预期输出、不通过怎么办与整体回滚。
- `docs/04-incident-report.md`：故障报告模板与一份脱敏示例。

## [0.3.0] - 2026-11-24
### Added
- `scripts/service-check.sh`：systemd / docker / proc 三后端取状态，重启次数与日志摘要进对齐表。
- `windows/inspect.ps1`：六项等价巡检，无管理员权限可跑。

## [0.2.0] - 2026-11-24
### Added
- `scripts/inspect.sh`：唯一入口，`--only` 分路调用并汇总最高退出码。
- `scripts/port-check.sh`：期望监听 / 期望空闲两类判定，被占时打印进程或降级提示。

### Fixed
- awk 内 `print p"|"w` 拼接在 gawk 5.1 报 unterminated string，改用 `printf` 输出三列。
- `pipefail` 下 lsof 无结果会中断脚本，补 `|| true` 后走降级提示，不再假死。

## [0.1.0] - 2026-11-24
### Added
- `checks/targets.yaml`：host / thresholds / services / ports 四块，services 支持三种后端。
- `scripts/disk-check.sh`：`df -P` 与 `df -i` 双检查，越线列一级目录 top5。

### Changed
- 参数错误统一返回 64，不与巡检状态码 1/2 混用。

### Fixed
- 子脚本缺可执行位时 `inspect.sh` 报 Permission denied；改 `bash` 显式调用并补 `chmod +x`。
