# CHANGELOG

格式：Keep a Changelog 精简版；仓库无远端、无版本标签，日期为真实提交日期。

## [Unreleased]
### 待验证
- A6 Windows 实跑、A7-b 他人按 README 独立操作，待外部条件。

## [0.6.0] - 2026-11-25
### Changed
- compose 去掉 disk-full 改 web-ok（nginx 8080），端口巡检有期望监听正例。
- disk-check 跳过 `/var/lib/docker/**` overlay/rootfs 挂载，挂载点 7→5、输出行 14→10。
- targets 新增 8080 期望监听；proc 无 counter 的注释改为只判存活。
### Fixed
- 删除克隆遗留 `origin`，仓库确无远端。

## [0.5.0] - 2026-11-25
### Added
- compose 演练靶机、`docs/02` 巡检计划、`docs/03` 故障手册、`README`。
### Fixed
- proc 无 counter 误报 WARN 改为只判存活；外部命令加 2–3 秒 timeout。

## [0.4.0] - 2026-11-24 · Added：`docs/01` 交付清单与回滚、`docs/04` 故障模板。
## [0.3.0] - 2026-11-24 · Added：`service-check` 三后端、`windows/inspect.ps1` 六项巡检。
## [0.2.0] - 2026-11-24 · Added：`inspect` 入口、`port-check` 双判定；Fixed：awk printf、lsof `|| true`。
## [0.1.0] - 2026-11-24 · Added：`targets.yaml`、`disk-check`；Fixed：参数错 64、子脚本执行位。
