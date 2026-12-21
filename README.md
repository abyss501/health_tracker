# 个人事务与作业管家

仓库地址：https://github.com/abyss501/health_tracker

森系奶油绿治愈风的 Flutter 安卓应用：把老师口头通知或一句自然语言，变成可执行的事务、材料、记账与提醒；用倒计时、时间轴、四象限、周历时间块、专注圆环把一天安排清楚；文件管家把散乱的作业文件 AI 分类重命名归档。全部数据存本地 SQLite（十张表），AI（通义千问 qwen-turbo）贯穿核心流程。支持四套主题与自定义配色、后台管理系统、背景图/贴纸素材（缺图自动降级为绘制图案），以及 3D 按压、抖动、小花粒子等内置动效，离线可见。

## 安装 APK（主交付物）

1. `flutter build apk --release` 生成 `build/app/outputs/flutter-apk/app-release.apk`；
2. 传到手机（数据线 / 微信文件传输）后点击安装，允许“安装未知来源应用”；
3. 首次打开为空状态，可点“加载示例数据”（示例内容已脱敏）或直接在「智能体·文件」粘贴一段通知；
4. 无需电脑、无需启动后端，全部核心功能离线可用。

**离线演示方法**：不启动后端直接使用 App，首页提醒条出现“后端未连接，已使用本地离线模式（点此查看）”，AI 断网时显示中文错误并保留输入；本地 SQLite 数据在杀进程/重启后仍在。

## 功能亮点

- **显著交互动效**：立体贴纸按钮（下压 4~6px、阴影 6→1.5px、颜色变深/变浅 18%、`elasticOut` 回弹）、点击抖动（`TweenSequence` 320ms，失败 ±10px）、5~8 个四叶草/小花/蝴蝶粒子（1 秒飘散）、森系漂浮背景（4~7 个元素循环漂浮/旋转/呼吸）、专注圆环呼吸、倒计时数字弹跳、主题 600ms 平滑过渡；
- **多主题与后台管理**：森系奶油绿 / 蓝绿手账 / 荧光蝴蝶森林 / 暖米治愈 / 自定义；后台可改主色、背景色、背景图（无/绿野营/四叶草/蝴蝶/水彩）、贴纸与粒子与抖动与 3D 按压开关、打卡样式、视图颜色、作息偏好、AI 模型，改完写入 SQLite 并即时生效；
- **智能体 · 文件（核心）**：一句话同时安排作业/会议/生活/提醒与记账；执行链路可视化（意图解析→任务分解→时间优先级判定→工具调用→结果反馈）；执行前写快照，执行后可"撤销本次智能体操作"；`agent_logs` 记录每次指令与工具链，可清空；同一页的第二个子页签保留文件归档与多格式导入；
- **看板仪表盘（折叠分区）**：Hero 卡（背景图 + 小猫贴纸 + 问候 + 专注环）、温柔提醒条（最多 2 条）、倒计时胶囊（最多 3 个）、四象限（每格 2 条 + 徽标可展开）、时间轴（最多 3 条）、材料打卡（最多 3 条）、2×3 立体快捷入口；
- **日程**：列表/周历切换；三类冲突检测 + 可撤销顺延；每任务"延期1天"；未来7天分组与步骤进度；
- **周历时间块**：周一至周日切换、今天高亮、全天条块、08:00–22:00 网格时间块，点击进详情；
- **记账**：手动记账、分类汇总条形图、删除；智能体"买打印纸35元"自动入账；
- **设置**：打卡样式三选一（变灰/划线/对勾徽标）、视图颜色四选一（固定/详情/分类/优先级）、作息与每天最多事务数、缓冲分钟、每日专注目标；
- **文件管家**：多选 PDF/DOCX/PPTX/TXT → AI 分类重命名建议 → 按课程子目录归档 → 记录可删（同时删本地文件）；
- **导入识别**：粘贴通知或导入文档，多事务卡片可编辑，模糊时间必须澄清确认后才可保存。

## 后端服务（可选增强，离线优先）

**架构主次**：手机 APK 是主交付物，本地 SQLite（十张规范表）是主数据库；FastAPI + SQLite 后端与 `/admin` 网页只作为"同步与演示加分后台"，**不是 App 启动或核心流程的前置条件**。后端断开时 App 自动离线运行，提示"后端未连接，已使用本地离线模式"，所有功能照常可用。

同级目录 `D:\projects\health_tracker_backend` 提供 FastAPI + SQLite 后端：

```powershell
cd D:\projects\health_tracker_backend\backend
.\start_backend.bat          # 自动装依赖（清华镜像）并启动 0.0.0.0:8000
# 或 python -m uvicorn main:app --host 0.0.0.0 --port 8000
```

- 管理后台：`http://127.0.0.1:8000/admin`（手机用电脑局域网 IP），含统计卡片、设备/任务/日志表格、主题编辑、刷新与确认清空；
- 接口：`/health`、`/api/sync/upload`、`/api/sync/download`、`/api/agent/log`、`/api/theme`、`/api/ai/proxy`（可选）、`/api/admin/stats|data|reset`；
- App 内「后台管理 → 后端服务与同步管理」可填地址、测试连接、上传快照、拉取数据、查看上次同步时间。**三种连接方式**：
  | 场景 | App 内填写的后端地址 | 额外操作 |
  | --- | --- | --- |
  | 安卓模拟器 | `http://10.0.2.2:8000` | 无 |
  | USB 真机（推荐） | `http://127.0.0.1:8000` | 电脑执行 `adb reverse tcp:8000 tcp:8000` |
  | 同一 Wi-Fi / 手机热点 | `http://电脑局域网IP:8000` | 以 `start_backend.bat` 打印的 IP 为准 |
- **离线演示方法**：不启动后端（或关掉电脑 WiFi）直接打开 App，首页会轻提示一次"后端未连接，已使用本地离线模式"，之后照常新建事务、AI 解析（用本地 secrets.dart）、记账、专注、归档；「后台管理 → 后端服务」显示红色呼吸点与离线文案，点"上传同步到后端"只提示失败，不丢任何本地数据。
- **APP 内后台管理 vs Web 管理后台**：前者在手机 App 里（离线可用，改主题/动效/偏好/日志/数据，并管理后端地址）；后者是电脑浏览器打开的 `/admin`（同一局域网，查看同步上来的设备/任务/日志、编辑全局主题、清空测试数据）。

## 十张本地数据表（personal_agent.db，v4）

| 表 | 用途 |
| --- | --- |
| homework_tasks | 事务：课程/标题/截止/类型/优先级/地点/格式/平台/状态 |
| task_steps | 进度步骤（is_done、sort_order） |
| task_materials | 材料清单（is_ready） |
| file_records | 归档文件（原名/路径/新名/课程分类） |
| user_preferences | 偏好：作息、每天最多、缓冲、打卡样式、着色模式、专注目标、主题与外观、动效开关、AI 模型、后端地址/设备标识/上次同步 |
| undo_records | 撤销快照：reschedule/postpone 存 deadline，agent 存新建 id |
| ledger_records | 记账：金额/分类/备注/日期 |
| countdown_events | 倒计时：标题/目标日期/图标 |
| focus_records | 专注：分钟数/日期 |
| agent_logs | 智能体日志：指令/步骤/工具调用/结果 |

升级策略：`onUpgrade(1→2→3→4)` 用 `CREATE TABLE IF NOT EXISTS` 补建新表，并用 `PRAGMA table_info` 检查后 `ALTER TABLE ADD COLUMN` 补齐 `done_style/color_mode/daily_focus_goal` 以及 v3 的 `theme_id/custom_primary_color/custom_bg_color/background_image/sticker_enabled/particle_enabled/shake_enabled/press_3d_enabled/ai_model` 与 v4 的 `backend_url/device_id/device_name/last_sync_time`，旧数据保留。

## AI 流程

```
通知/文档 ──► DocumentParser 提取文本 ──► parseNoticeOrDocument ──► 可编辑事务卡片 ──► 写库
一句话指令 ──► parseAgentInstruction ──► items + ledgers + tool_plan
             └─► 执行链路：意图解析 → 任务分解 → 时间/优先级判定 → 本地工具写库 → 结果反馈
                 （写 homework_tasks / task_steps / task_materials / ledger_records / agent_logs）
详情页 ──► splitSteps（覆盖未完成步骤）
文件管家 ──► classifyFiles（原名→课程/新名）──► 复制归档 + file_records
```

接口 `https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions`，模型 `qwen-turbo`，超时 20 秒；断网提示"网络连接失败，请检查网络后重试"，解析失败提示"AI返回内容无法解析，请重试"。

## 配置 AI 密钥（App 内直接填写）

打开「后台管理 → AI 状态」，把 `sk-` 开头的千问 Key 粘贴到输入框，点“保存密钥”立即生效，无需改文件、无需重新打包；密钥保存在本地 SQLite（`user_preferences.ai_api_key`），界面不回显明文。“清除密钥”会回退到 `lib/secrets.dart`。

### 备选：写入 secrets.dart

密钥不进版本库（`.gitignore` 已忽略 `lib/secrets.dart`）：

```dart
// lib/secrets.dart
const String kQwenApiKey = '在这里填你的千问Key';
```

未配置时应用不崩溃，AI 功能提示：**未配置AI密钥，请先在secrets.dart中填写**。后台管理「AI 状态」卡只显示"已配置/未配置"与当前模型（qwen-turbo / qwen-plus），不显示 Key 明文。

## 运行与打包

```powershell
# 规避 Windows 中文用户名导致的 ninja/Gradle 缓存报错
$env:PUB_CACHE="D:\pub_cache"; $env:GRADLE_USER_HOME="D:\gradle_home"

& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" clean
& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" pub get
& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" analyze   # 0 issues
& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" test      # 全部通过
& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" build apk --release
# 产物：build\app\outputs\flutter-apk\app-release.apk
```

`AndroidManifest.xml` 已配置 `INTERNET` 权限与 label"个人事务与作业管家"；`gradle.properties` 含 `kotlin.incremental=false` 与 `org.gradle.jvmargs=-Xmx4096m -Dfile.encoding=UTF-8`。

## 提交记录（三轮迭代，节选）

| 阶段 | 代表提交 |
| --- | --- |
| 健康记录底座 | 初始仓库与本地表结构 |
| 重构为大作业管家 | `融合改造完成`、文件归档与冲突顺延 |
| 融合智能体与视觉 | `e6a9699`/`6339fe0`/`5873d88`/`3c824c7`/`4f04dc3`/`43ec3f6` 等 20+ 次 |

## 提交记录（本轮多主题与动效升级）

```
6339fe0 全面重做交互动效：3D按压、颜色深浅变化、点击抖动、小花四叶草粒子与背景漂浮
e0b26e2 新增FastAPI后端与管理后台，Flutter端支持离线SQLite与后端同步
9e7982c feat(动效与导航): 首页折叠分区+按钮3D/粒子动效，文件与智能体合并为三 Tab
70ba7e6 feat(主题): 新增多主题配色与后台设置扩展，接入素材图片与绘制兜底
0d4f415 接入与动效：首页森系仪表盘四象限专注计时、日程列表周历切换、文件与导入详情页治愈风格与测试
11ca154 新增页面：周历时间块、记账汇总、打卡样式设置、智能体自然语言指令与工具调用日志
9801d8b 森系视觉基础：奶油绿主题、CustomPainter小猫插画与动效组件库，数据库升级十表
```

更早的融合改造与底座迭代见《作品说明文档》第 8 节。

## 个人事务智能体测试场景（真机验收清单）

1. **多主题切换**：首页右上角调色板 → 依次点四套主题卡片，整个应用（看板/日程/智能体/后台）配色与导航立刻变化，不重启；
2. **素材与降级**：后台选"四叶草天空 / 发光蝴蝶森林 / 水彩绿边框"，Hero 卡背景随之更换；把 `assets/images/bg_clover.png` 临时改名后再进页面，应显示同名色系渐变而非崩溃；
3. **动效开关**：后台关闭"粒子/抖动/3D 按压"后再点按钮，粒子与抖动消失、按压变平；
4. **自然语言多意图**：在「智能体·文件」→「智能体指令」输入"下周三前把高数第三章作业PDF交到雨课堂，需要PDF报告和源码；周五15:00在A201开班会；买打印纸35元" → 解析出 2 个事务 + 1 笔记账，确认执行后首页出现新事务、记账页出现 35 元；
5. **撤销**：执行后点"撤销本次智能体操作"，新建事务与记账同时消失；
6. **模糊澄清**：指令里写"尽快交作业" → 出现"时间待确认"卡片，不确认无法执行；
7. **首页折叠**：四象限某格超过 2 条时点标题展开/收起；时间轴与材料区点"查看全部"进对应页面；
8. **冲突与顺延**：设置里把每天最多改为 2，建 3 件同日事务 → 日程页出现冲突卡 →"应用调整" →"撤销上次调整"恢复；
9. **专注与记账**：首页点"开始专注"走完/提前完成 → 专注分钟累加；记账页"记一笔"后分类汇总更新；
10. **断网兜底**：飞行模式下点"让智能体解析"，提示"网络连接失败，请检查网络后重试"，输入保留、不崩溃。
11. **明显动效**：点任意立体按钮观察下压、阴影收缩、抖动与小花迸发；后台关闭"粒子/抖动/3D 按压"后对比效果差异；
12. **后端同步**：电脑运行 `start_backend.bat`，App 后台填地址→测试连接（呼吸圆点变绿）→上传→打开 `/admin` 看到设备与任务表格→改主题保存→App「从后端拉取数据」恢复。

## 目录结构

```
lib/
├── main.dart                  # 三 Tab 与弹性底部导航、主题 ListenableBuilder
├── app_state.dart             # 全局数据版本号
├── database_helper.dart       # 十表数据库（v3）
├── theme/
│   ├── app_theme.dart         # 4 套主题 + 自定义 + 背景选项
│   ├── theme_controller.dart  # 主题/设置 ChangeNotifier
│   └── sen_theme.dart         # 森系基准常量与卡片装饰
├── widgets/
│   ├── fx.dart                # 3D 按压/抖动/粒子/贴纸/背景/折叠分区
│   ├── fx_effects.dart        # 立体贴纸按钮/抖动/粒子/漂浮背景/呼吸脉冲
│   ├── sen_art.dart           # 小猫/叶片 CustomPainter
│   └── sen_widgets.dart       # 卡片/动效/空状态/圆环/路由
├── services/
│   ├── ai_service.dart        # 四条 AI 链路
│   ├── document_parser.dart   # PDF/DOCX/PPTX/TXT 提取
│   └── sample_data_service.dart # 示例数据
└── pages/
    ├── home_page.dart         # 看板（折叠分区）
    ├── admin_page.dart        # 后台管理
    ├── schedule_page.dart     # 日程（列表/周历）
    ├── agent_hub_page.dart    # 智能体·文件（双子页签）
    ├── agent_page.dart        # 日程实现（列表/周历/冲突）
    ├── week_calendar_page.dart# 周历时间块
    ├── agent_chat_page.dart   # 智能体指令
    ├── agent_log_page.dart    # 调用日志
    ├── ledger_page.dart       # 记账
    ├── settings_page.dart     # 打卡样式与偏好
    ├── files_page.dart        # 文件归档
    ├── import_pdf_page.dart   # 粘贴通知/导入
    ├── homework_detail_page.dart
    └── add_homework_page.dart
assets/images/                 # 4 张背景 + 4 张贴纸（缺失自动降级）

../health_tracker_backend/
└── backend/main.py            # FastAPI + SQLite 同步服务与 /admin 管理后台
```
