# ZV Manager 迭代清单

> 想法池：想到什么记在这里，下次迭代从此挑项做，做完移入 `docs/CHANGELOG.md`。
> 状态标记：`待评估` / `待做` / `进行中` / `已做`（已做的不留在本表，写进 CHANGELOG）。

## 待做（明确的小改进）

| 优先级 | 想法 | 影响范围 | 状态 |
|--------|------|----------|------|
| 高 | 全项目 `flutter analyze` 清历史遗留告警，使 CI 的 `flutter_check` 全绿 | 依赖 API 适配、通知插件、主题类 | 待做 |
| 中 | 自动备份增加「导出备份文件到手机共享目录 / 从文件导入」，用于换机迁移 | `backup_service.dart`、`backup_page.dart` | 待评估 |
| 中 | `test/backup_service_test.dart` 在真实 Flutter 环境跑通并纳入 CI | `test/`、`.workflow/flutter-ci.yml` | 待做 |

## 想法池（想到即追加）

| 日期 | 想法 | 备注 |
|------|------|------|
| 2026-12-26 | 把「源码打包」做成一键脚本，交付给打包者时只需要一条命令 | 已落地 `scripts/package_source.sh` |

## 已知限制（不要误当 bug 反复排查）

- **Web 版无法真实连接 RCON/SSH**：`dart:io Socket` 在浏览器被禁用，需 WebSocket 中转服务；Web 包仅作展示/演示。
- **Gitee v2.6/v2.7 APK 直链曾 404**：官网下载入口锁定真实可用的 v2.5.1，发新版前需先验证直链。
- **官方基岩版 BDS 不内置 RCON**：v3.0 状态探测走 UDP 19132（无需 RCON），但远程命令需服务端装 RCON 桥；`list` 不返回 UUID，基岩玩家列表仅显示昵称。
- **AI API Key 不进自动备份**：出于防泄露刻意排除，属设计行为。
- **Flutter SDK 版本差异**：本机 Flutter 3.24.5 / Dart 3.5.4 与项目依赖约束不匹配；打包者请使用满足 `pubspec.yaml` 依赖的较新 Flutter 3.x。
