# 个人事务与作业管家

森系奶油绿治愈风的 Flutter 安卓应用：把老师口头通知或一句自然语言，变成可执行的事务、材料、记账与提醒；用倒计时、时间轴、四象限、周历时间块、专注圆环把一天安排清楚；文件管家把散乱的作业文件 AI 分类重命名归档。全部数据存本地 SQLite（十张表），AI（通义千问 qwen-turbo）贯穿核心流程，所有插画与动效由 Flutter 内置能力绘制，离线可见。

## 功能亮点

- **智能体（核心）**：一句话同时安排作业/会议/生活/提醒与记账；执行链路可视化（意图解析→任务分解→时间优先级判定→工具调用→结果反馈）；执行前写快照，执行后可"撤销本次智能体操作"；`agent_logs` 记录每次指令与工具链，可清空；
- **看板仪表盘**：森系问候区（CustomPainter 小猫 + 专注进度）、倒计时卡片、25 分钟专注圆环、今天/明天时间轴、四象限待办、材料打卡格子、温柔提醒、六个快捷入口；
- **日程**：列表/周历切换；三类冲突检测 + 可撤销顺延；每任务"延期1天"；未来7天分组与步骤进度；
- **周历时间块**：周一至周日切换、今天高亮、全天条块、08:00–22:00 网格时间块，点击进详情；
- **记账**：手动记账、分类汇总条形图、删除；智能体"买打印纸35元"自动入账；
- **设置**：打卡样式三选一（变灰/划线/对勾徽标）、视图颜色四选一（固定/详情/分类/优先级）、作息与每天最多事务数、缓冲分钟、每日专注目标；
- **文件管家**：多选 PDF/DOCX/PPTX/TXT → AI 分类重命名建议 → 按课程子目录归档 → 记录可删（同时删本地文件）；
- **导入识别**：粘贴通知或导入文档，多事务卡片可编辑，模糊时间必须澄清确认后才可保存。

## 十张本地数据表（personal_agent.db，v2）

| 表 | 用途 |
| --- | --- |
| homework_tasks | 事务：课程/标题/截止/类型/优先级/地点/格式/平台/状态 |
| task_steps | 进度步骤（is_done、sort_order） |
| task_materials | 材料清单（is_ready） |
| file_records | 归档文件（原名/路径/新名/课程分类） |
| user_preferences | 偏好：作息、每天最多、缓冲、打卡样式、着色模式、专注目标 |
| undo_records | 撤销快照：reschedule/postpone 存 deadline，agent 存新建 id |
| ledger_records | 记账：金额/分类/备注/日期 |
| countdown_events | 倒计时：标题/目标日期/图标 |
| focus_records | 专注：分钟数/日期 |
| agent_logs | 智能体日志：指令/步骤/工具调用/结果 |

升级策略：`onUpgrade(1→2)` 用 `CREATE TABLE IF NOT EXISTS` 补建四张新表，并用 `PRAGMA table_info` 检查后 `ALTER TABLE ADD COLUMN` 补齐 `done_style/color_mode/daily_focus_goal`，旧数据保留。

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

## 配置 secrets.dart

密钥不进版本库（`.gitignore` 已忽略 `lib/secrets.dart`）：

```dart
// lib/secrets.dart
const String kQwenApiKey = '在这里填你的千问Key';
```

未配置时应用不崩溃，AI 功能提示：**未配置AI密钥，请先在secrets.dart中填写**。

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

## 提交记录（本轮视觉与智能体升级）

```
0d4f415 接入与动效：首页森系仪表盘四象限专注计时、日程列表周历切换、文件与导入详情页治愈风格与测试
11ca154 新增页面：周历时间块、记账汇总、打卡样式设置、智能体自然语言指令与工具调用日志
9801d8b 森系视觉基础：奶油绿主题、CustomPainter小猫插画与动效组件库，数据库升级十表
01b3f44 文档：作品说明文档转换为Word格式并保留十板块与完成度对照表
86e9cc6 融合改造完成：个人事务与作业管家多格式解析、口头通知、冲突调整撤销、文件归档与文档
```

更早的融合改造与底座迭代见《作品说明文档》第 8 节。

## 个人事务智能体测试场景（真机验收清单）

1. **自然语言多意图**：在智能体页输入"下周三前把高数第三章作业PDF交到雨课堂，需要PDF报告和源码；周五15:00在A201开班会；买打印纸35元" → 解析出 2 个事务 + 1 笔记账，点"确认执行"看到链路逐个点亮，首页出现新事务、记账页出现 35 元学习用品；
2. **撤销**：执行后点"撤销本次智能体操作"，新建事务与记账同时消失；
3. **模糊澄清**：指令里写"尽快交作业" → 出现"时间待确认"卡片，不确认无法执行；
4. **冲突与顺延**：设置里把每天最多改为 2，建 3 件同日事务 → 日程页出现冲突卡 →"应用调整" →"撤销上次调整"恢复；
5. **周历与四象限**：日程页切"周历"，点不同日期看到全天条块与时间块；首页四象限按 3 天窗口与优先级正确分桶；
6. **专注与记账**：首页点"开始专注"走完/提前完成 → 专注分钟累加；记账页"记一笔"后分类汇总条形图更新；
7. **样式设置**：设置页切换"打卡后划横线/变灰/对勾徽标"与颜色模式，返回首页勾选任务看效果变化；
8. **断网兜底**：飞行模式下点"让智能体解析"，提示"网络连接失败，请检查网络后重试"，输入保留、不崩溃。

## 目录结构

```
lib/
├── main.dart                  # 四 Tab 与弹性底部导航
├── app_state.dart             # 全局数据版本号
├── database_helper.dart       # 十表数据库
├── theme/sen_theme.dart       # 森系配色与卡片规范
├── widgets/
│   ├── sen_art.dart           # 小猫/叶片 CustomPainter
│   └── sen_widgets.dart       # 卡片/动效/空状态/圆环/路由
├── services/
│   ├── ai_service.dart        # 四条 AI 链路
│   └── document_parser.dart   # PDF/DOCX/PPTX/TXT 提取
└── pages/
    ├── home_page.dart         # 看板仪表盘
    ├── agent_page.dart        # 日程（列表/周历）
    ├── week_calendar_page.dart# 周历时间块
    ├── agent_chat_page.dart   # 智能体指令
    ├── agent_log_page.dart    # 调用日志
    ├── ledger_page.dart       # 记账
    ├── settings_page.dart     # 样式与偏好
    ├── files_page.dart        # 文件管家
    ├── import_pdf_page.dart   # 粘贴通知/导入
    ├── homework_detail_page.dart
    └── add_homework_page.dart
```
