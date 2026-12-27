# ZV Manager

> 你的手机，就是服务器控制台

ZV Manager 是一款轻量、安全的 Minecraft 服务器远程管理工具。通过 RCON 协议，让你随时随地用手机管理你的服务器，无需打开电脑。

---

## 功能特性

| 模块 | 功能 | 状态 |
|------|------|------|
| 服务器管理 | 添加/编辑/删除服务器 | ✅ |
| 服务器管理 | 多服务器切换 | ✅ |
| 状态监控 | 实时在线人数 | ✅ |
| 状态监控 | TPS 监控 | ✅ |
| 玩家管理 | 查看玩家列表 | ✅ |
| 玩家管理 | 授予/撤销 OP | ✅ |
| 玩家管理 | 踢出/封禁玩家 | ✅ |
| 玩家管理 | 批量操作玩家 | ✅ |
| 控制台 | RCON 模式 | ✅ |
| 控制台 | 快速命令预设 | ✅ |
| 主题 | 浅色/深色/跟随系统 | ✅ |
| 主题 | 多主题配色（绿 / 海蓝 / 星紫 / 暖橙 / 樱粉）+ 胶囊开关式选项 | ✅ v2.0.3 新增 |
| 支持 | 爱发电赞助 + 官方 QQ 群加群入口（关于页 / 设置页） | ✅ v2.0.3 新增 |
| 状态监控 | 定时轮询服务器在线状态（30 秒 / 1 / 2 / 5 分钟可选） | ✅ v2.1 新增 |
| 状态监控 | 离线 / 恢复 / 玩家上线系统通知（Android 13+ 运行时授权） | ✅ v2.1 新增 |
| 外观 | 液态玻璃（玻璃体厚度渐变 + 顶部入射光 + 边缘透镜聚光 + 内侧暗边 + 入场流动高光；面板 / 顶栏 / 底栏全覆盖，可开关） | ✅ v2.2 新增 / v2.4 重做 |
| 壁纸 | 自定义壁纸 | ✅ |
| 数据 | 加密存储 | ✅ |
| 数据备份 | 自动备份（每日首次使用 + 服务器变更后 debounce）与手动备份，本地滚动保留最近 5 份，一键恢复服务器配置与全部设置；API Key 不备份防泄露 | ✅ v2.8 新增 |
| 模组管理 | SFTP 浏览 mods/plugins 目录 | ✅ v2.0 新增 |
| 模组管理 | 上传/删除/重命名 jar | ✅ v2.0 新增 |
| 模组管理 | 解析 fabric.mod.json / plugin.yml 元数据（名称/版本/作者/依赖） | ✅ v2.0 新增 |
| 下载中心 | Modrinth 搜索与下载（支持 MC 版本/加载器筛选） | ✅ v2.0 新增 |
| 下载中心 | 多任务并发队列（默认 3）、断点续传、失败指数退避重试 | ✅ v2.0 新增 |
| 下载中心 | 镜像线路（MCIM 国内镜像 / 官方 / 自定义）+ 一键测速自动选线，镜像连接失败自动回退官方源 | ✅ v2.0 新增 |
| 下载中心 | 下载完成自动经 SFTP 上传到服务器对应目录 | ✅ v2.0 新增 |
| 终端 | SSH Shell（xterm 终端、快捷键栏、多会话标签、断线自动重连） | ✅ v2.0 新增 |
| UI | Dashboard 卡片式首页 + 底部导航（服务器/控制台/玩家/模组/AI/音乐/我的）；卡片 ZL3 重做（状态色条 + 图标块 + 人数/TPS/延迟三段指标），音乐播放中导航显示呼吸光点 | ✅ v2.0 新增 / v2.5.1 重做 |
| 平板 / 横屏 | 响应式布局：≥600dp 自动切换左侧导航栏 + 内容限宽居中，Dashboard 状态卡宽屏 4 列，AI 气泡限宽；横屏不锁死，全屏幕适配 | ✅ v2.6 新增 |
| UI / 液态玻璃 | Apple 风格 Liquid Glass：背景模糊 + 过饱和、边缘青/品红/暖白色散描边、常驻镜面高光带、顶部入射光与厚度暗边，覆盖面板/顶栏/底栏 | ✅ v2.7 升级 |
| UI | 全站 ZL2 风格（分组圆角面板 / 两行式设置行 / 胶囊开关 / 透明沉浸顶栏） | ✅ v2.0 新增 |
| UI | 控制台日志级别着色（INFO 绿 / WARN 黄 / ERROR 红） | ✅ v2.0 新增 |
| 依赖仓库 | SQLite 依赖索引 + 增量同步 + 依赖树查询 + 缺失依赖一键补齐 + 重复检测 | ✅ v2.0 新增 |
| AI 助手 | DeepSeek 满血模型对话（满血 V3 通用 / 满血 R1 推理，非轻量/蒸馏版，Key 本地加密） | ✅ v2.4 新增 |
| 光晕 | 页面底层柔和主题色氛围光（可开关） | ✅ v2.4 新增 |
| 自定义主题 | 从色盘选任意种子色生成整套 M3 配色 | ✅ v2.4 新增 |
| 快速服务器 | 服务器表单一键模板快填（本机 / 面板服等） | ✅ v2.4 新增 |
| 启动器拉起 | 一键跳转系统桌面（适配大众安卓启动器） | ✅ v2.4 新增 |
| 性能 | 壁纸图层重绘隔离 + 滚动列表预渲染缓存 | ✅ v2.4 新增 |
| 本地音乐 | 扫描本机音频、搜索、播放/暂停/上下曲、进度拖动、列表/单曲/随机循环（系统 MediaPlayer，零第三方依赖） | ✅ v2.5 新增 |
| 基岩版管理 | Java / 基岩版双版本族：基岩版 UDP 19132 状态探测、RCON 桥命令执行、allowlist 等命令自动适配、玩家列表兼容 | ✅ v3.0 新增 |

### 基岩版使用说明

添加服务器时选择「基岩版」，并选择「基岩版（BDS / PocketMine）」快速模板：

- **在线状态**：通过 UDP 19132（RakNet Unconnected Ping）探测，可显示在线人数、最大人数、版本与延迟；无需 RCON 即可看状态。
- **远程命令 / 玩家管理**：官方 Bedrock Dedicated Server **不内置 RCON**，需在服务端开启 RCON 桥（如 PocketMine-MP 的 RCON，或 bedrock-rcon 类插件），再填写 RCON 桥端口与密码（常见 19130 / 25575）。
- **命令差异**：`whitelist` 自动转为 `allowlist`，`list uuids` 自动转为 `list`；基岩版 `list` 不返回 UUID，玩家列表仅显示昵称。

## 技术栈

| 项目 | 说明 |
|------|------|
| **版本** | 3.0.0 |
| **框架** | Flutter 3.x |
| **语言** | Dart 3.x |
| **目标平台** | Android 7.0+（平板 / 横屏适配） |
| **通信协议** | RCON + RakNet UDP 19132（基岩版状态）+ SSH/SFTP (dartssh2) |
| **本地存储** | Shared Preferences + Flutter Secure Storage + SQLite (依赖索引) |
| **状态管理** | Provider |
| **主题** | Material 3 + ZL2 风格组件库（`core/widgets/z_widgets.dart`）+ 5 套主题配色 |
| **网络** | Dio（Modrinth API / 镜像线路 / 下载队列） |
| **国际化** | 轻量 i18n（`core/l10n/strings.dart`，中 / 英） |
| **通知** | flutter_local_notifications（状态监控提醒，Android 13+ 运行时授权） |

---

## 项目结构

```
lib/
├── main.dart                              # 应用入口
├── app.dart                               # MaterialApp 配置、全局壁纸层
├── core/
│   ├── l10n/
│   │   └── strings.dart                   # 轻量 i18n（S.t / S.f / T）
│   ├── services/
│   │   ├── ai_service.dart                # DeepSeek 满血模型客户端
│   │   ├── backup_service.dart            # 配置备份（自动/手动/恢复/滚动保留）
│   │   ├── dependency_index_service.dart  # 依赖索引（SQLite 增量同步 / 依赖树）
│   │   ├── download_manager.dart          # 下载队列（并发 / 断点续传 / 退避重试）
│   │   ├── jar_metadata.dart              # jar 元数据解析（fabric.mod.json / plugin.yml）
│   │   ├── mirror_service.dart            # 镜像线路（MCIM / 官方 / 自定义）+ 测速
│   │   ├── modrinth_api.dart              # Modrinth API 客户端（镜像故障回退官方）
│   │   ├── music_service.dart             # 本地音乐通道封装（播放 / 扫描 / 状态流）
│   │   ├── notification_service.dart      # 系统通知（通道 / 权限 / 长文本）
│   │   ├── server_monitor_service.dart    # 状态监控（轮询 / 状态转移 / 抖动保护）
│   │   ├── sftp_service.dart              # SFTP 文件传输
│   │   └── ssh_shell_service.dart         # SSH Shell 会话
│   ├── theme/
│   │   └── app_theme.dart                 # Material 3 主题 + ZL2 配色
│   ├── utils/
│   │   ├── app_links.dart                 # 外部链接配置（爱发电 / 官方 QQ 群）
│   │   ├── background_service.dart        # 后台保活
│   │   ├── command_preset_service.dart    # 控制台命令预设
│   │   ├── rcon_client.dart               # RCON 客户端
│   │   ├── rcon_stream_parser.dart        # RCON 流解析
│   │   ├── release_notes.dart             # 版本更新日志（按版本聚合）
│   │   ├── responsive.dart                # 响应式断点（平板/横屏 ≥600dp + 内容限宽）
│   │   ├── update_info.dart               # 更新信息模型
│   │   └── update_service.dart            # Gitee Release 更新检查 / 安装
│   └── widgets/
│       ├── background_widget.dart         # 全局壁纸背景（交叉淡入防闪）
│       ├── empty_state_page.dart          # 空态占位页
│       ├── liquid_glass.dart              # 真正液态玻璃光学层（厚度/边缘聚光/光泽）
│       ├── playing_dot.dart               # 导航播放中呼吸光点（胶囊 / 平板 Rail 共用）
│       ├── update_dialog.dart             # 版本更新弹窗（更新日志 / 下载进度）
│       ├── user_agreement_dialog.dart     # 用户守则弹窗
│       └── z_widgets.dart                 # ZL2 公共组件库（ZPanel / ZRow / ZSwitch / ZAppBar / ZSheetRow …）
├── data/
│   └── services/
│       └── secure_storage_service.dart    # 加密存储
├── features/
│   ├── ai/
│   │   └── ai_page.dart                   # AI 助手（DeepSeek 对话）
│   ├── console/
│   │   └── console_page.dart              # RCON 控制台（日志着色 / 预设命令）
│   ├── dashboard/
│   │   ├── dashboard_page.dart            # 首页（状态宫格 / 服务器列表 / 快捷入口）
│   │   └── server_picker_bar.dart         # 服务器切换条
│   ├── download/
│   │   └── download_page.dart             # 下载中心（Modrinth 搜索 + 任务队列）
│   ├── mod_manager/
│   │   ├── dependency_tree_page.dart      # 依赖树 / 缺失补齐 / 重复检测
│   │   ├── mod_detail_page.dart           # 模组详情
│   │   ├── mod_list_page.dart             # 模组 / 插件列表
│   │   └── mod_provider.dart              # 模组状态
│   ├── player_management/
│   │   ├── player_list_page.dart          # 玩家列表（OP / 踢出 / 封禁 / 批量）
│   │   └── player_service.dart            # 玩家数据服务
│   ├── music/
│   │   └── music_page.dart                # 本地音乐（列表 / 搜索 / 播放控制）
│   ├── server_list/
│   │   ├── server_card.dart               # 服务器卡片
│   │   ├── server_form_dialog.dart        # 添加 / 编辑弹窗（含 SSH 配置）
│   │   └── server_list_page.dart          # 服务器列表
│   ├── settings/
│   │   ├── about_page.dart                # 关于 / 检查更新
│   │   ├── backup_page.dart              # 数据备份管理（开关/立即备份/恢复）
│   │   ├── download_settings_page.dart    # 下载设置（镜像线路 / 测速 / 并发）
│   │   ├── help_page.dart                 # 使用教程
│   │   ├── server_log_page.dart           # 服务器日志
│   │   ├── settings_page.dart             # 设置主页
│   │   └── wallpaper_settings.dart        # 壁纸设置
│   ├── shell/
│   │   └── main_shell.dart                # 底部导航壳（7 个 Tab）
│   └── terminal/
│       └── terminal_page.dart             # SSH 终端（xterm / 多会话 / 快捷键）
└── providers/
    ├── ai_provider.dart                   # AI 助手（DeepSeek 会话 / Key）
    ├── download_provider.dart             # 下载任务状态
    ├── glass_provider.dart                # 液态玻璃外观开关
    ├── glow_provider.dart                 # 光晕氛围开关
    ├── language_provider.dart             # 语言状态
    ├── music_provider.dart                # 本地音乐状态
    ├── rcon_provider.dart                 # RCON 状态
    ├── server_provider.dart               # 服务器状态
    ├── theme_provider.dart                # 主题状态
    └── wallpaper_provider.dart            # 壁纸状态
```

顶层目录：

| 目录 | 说明 |
|------|------|
| `android/` `web/` | 各平台工程 |
| `assets/` | 图片 / 图标资源 |
| `docs/` | 用户守则、更新日志、迭代清单、打包者说明 |
| `test/` | 单元测试 |
| `third_party/dartssh2/` | 本地 dartssh2 副本（pubspec 以 path 依赖引入） |

---

## 持续迭代与打包交付

| 文件 | 用途 |
|------|------|
| `docs/CHANGELOG.md` | 更新日志：每次增量改动的版本、内容、影响文件、验证状态 |
| `docs/ROADMAP.md` | 迭代清单：候选改进与已知限制，想到即记 |
| `docs/BUILD_GUIDE.md` | 给打包者的环境要求与构建命令 |
| `scripts/package_source.sh` | 一键源码打包：`./scripts/package_source.sh [标签] [输出目录]` |

每次迭代后运行打包脚本，自动读取 `pubspec.yaml` 版本、排除缓存目录并校验包内无旧 API 残留，产出可直接发给打包者的源码压缩包。

---
