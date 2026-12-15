# 个人事务与作业管家

Flutter 原生安卓应用：把老师口头通知/作业要求文档变成可执行的事务清单，AI 识别多个事务、推算模糊时间、拆解进度、按课程归档作业文件，并做日程冲突检测与可撤销顺延。本地 SQLite 六张表，AI（通义千问 qwen-turbo）贯穿核心流程，全部数据存储在本机。

## 功能亮点

- **粘贴通知/导入文档**：支持 PDF/DOCX/PPTX/TXT 提取文字（旧版 .doc/.ppt 友好提示转存），AI 一次识别全部作业/会议/生活事务，模糊时间（"下周三""尽快"）自动推算，不确定的弹出澄清问题，用户确认后才能保存；
- **作业看板**：近 3 天紧急提醒、当天事务过多提醒、材料未齐提醒、全部事务列表（类型/优先级/材料进度/剩余天数）；
- **事务详情**：材料清单勾选核对、进度步骤勾选、AI 拆解进度（只覆盖未完成步骤）、3 天内 Agent 主动提醒"需要我帮你拆解剩余进度吗"；
- **进度提醒（协同智能体）**：未来 7 天日程分组、步骤进度百分比；三类冲突检测（单日超载/中高优先级间隔小于缓冲/会议撞高优作业），"应用调整"一键顺延到避开睡觉时间的空闲时段，执行前写快照可一键撤销；每条事务可"延期 1 天"；偏好设置（起床/睡觉/每天最多/缓冲分钟）实时影响冲突规则；
- **文件管家**：选择多个本地作业文件 → AI 判断课程并生成规范文件名 → 确认后按课程子目录复制归档到应用文档目录 → 归档记录可查看/删除。

## 六张本地数据表（personal_agent.db）

| 表 | 用途 |
| --- | --- |
| homework_tasks | 事务主表：课程/标题/截止/类型/优先级/地点/格式/平台/状态 |
| task_steps | 事务的进度步骤（is_done、sort_order） |
| task_materials | 事务的材料清单（is_ready） |
| file_records | 归档文件记录（原文件名/归档路径/新文件名/课程分类） |
| user_preferences | 偏好：起床、睡觉、每天最多事务数、缓冲分钟 |
| undo_records | 顺延/延期前的 deadline 快照（action_type + snapshot_json），支撑撤销 |

关系：`homework_tasks` 1—N `task_steps` / `task_materials`（删除事务级联删除）；其余三张独立。全部读写封装在 `lib/database_helper.dart`，数据库异常向上抛出由 UI 呈现。

## AI 流程

```
粘贴文字/导入文档 ──► DocumentParser 提取文本 ──► AIService.parseNoticeOrDocument
                                                    │ 输出 {"items":[...]}（含 ambiguous/clarify_question）
                                                    ▼
                                     导入页可编辑卡片 ──用户确认──► homework_tasks / task_steps / task_materials
事务详情 ──► AIService.splitSteps（4~6步，覆盖未完成步骤）
文件管家 ──► AIService.classifyFiles（原文件名→课程/新文件名）──用户确认──► 复制归档 + file_records
```

接口：`https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions`，模型 `qwen-turbo`，超时 20 秒，统一做 ```json 清理与解析兜底；断网/超时提示"网络连接失败，请检查网络后重试"。

## 配置 secrets.dart

密钥不进版本库（.gitignore 已忽略 `lib/secrets.dart`）。复制模板并填入真实 Key：

```dart
// lib/secrets.dart
const String kQwenApiKey = '在这里填你的千问Key'; // 换成你的通义千问APIKey
```

未配置时应用不崩溃，AI 功能会提示：**未配置AI密钥，请先在secrets.dart中填写**。

## 运行与打包

```powershell
# 规避 Windows 中文用户名导致的 ninja/Gradle 缓存报错，先设置英文缓存目录
$env:PUB_CACHE="D:\pub_cache"; $env:GRADLE_USER_HOME="D:\gradle_home"

& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" pub get
& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" analyze   # 0 issues
& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" test      # 测试通过
& "D:\flutter_windows_3.50.3-stable\flutter\bin\flutter.bat" build apk --release
# 产物：build\app\outputs\flutter-apk\app-release.apk
```

`android/app/src/main/AndroidManifest.xml` 已配置 `INTERNET` 权限与应用名"个人事务与作业管家"；`android/gradle.properties` 已包含 `kotlin.incremental=false` 与 `org.gradle.jvmargs=-Xmx4096m -Dfile.encoding=UTF-8`。

## 三轮融合迭代记录（git log --oneline）

```
3e9131f 打包修复：稳定英文缓存路径并成功构建个人事务与作业管家Release APK
272cbbe 融合改造3：统一空状态与断网错误重试，修复多格式文件归档稳定性并完成测试
1349d9e 融合改造2：实现事务冲突检测与可撤销顺延、延期滚动重排、材料清单核对、偏好设置和模糊时间澄清
a156470 融合改造1：升级六表数据库，修复Release联网权限，支持PDF/DOCX/PPTX/TXT解析与口头通知多事务识别
```

更早的底座迭代与健康助手→大作业管家重构记录见《作品说明文档》第 8 节。

## 个人事务智能体测试场景（真机验收清单）

1. **模糊时间澄清**：粘贴"下周三交高数第三章作业，周五下午开班会"，AI 应给出推算日期；把一条故意改成含糊表述（如"尽快"），识别后卡片出现"时间待确认"澄清问题，不确认就无法保存；
2. **冲突消解与撤销**：偏好里把"每天最多"设为 2，添加 3 条同日事务 → 日程页出现"单日过载"冲突卡 → 点"应用调整"顺延 → 点"撤销上次调整"恢复原时间；
3. **延期重排**：任一事务点"延期 1 天"，确认后截止时间+1 天且可撤销；
4. **材料缺失提醒**：首页出现"材料未齐"提醒（示例事务的材料 0/3），进详情勾选备齐后提醒消失；
5. **多格式文件归档**：文件管家选择 PDF/DOCX/PPTX/TXT 各一个 → AI 分类重命名 → 确认归档 → 到应用文档目录"作业归档/课程名"验证文件存在，删除记录后文件同步删除；
6. **断网与密钥**：飞行模式下点"AI识别"，应提示"网络连接失败，请检查网络后重试"且不崩溃、不清空输入。

## 目录结构

```
lib/
├── main.dart                  # 三Tab框架与主题
├── database_helper.dart       # 六表数据库单例
├── secrets.dart               # 千问APIKey（不入库）
├── services/
│   ├── ai_service.dart        # 通知解析/拆解/文件分类
│   └── document_parser.dart   # PDF/DOCX/PPTX/TXT提取
└── pages/
    ├── home_page.dart         # 作业看板
    ├── import_pdf_page.dart   # 粘贴通知/导入要求
    ├── add_homework_page.dart # 手动添加/编辑
    ├── homework_detail_page.dart # 详情与进度
    ├── files_page.dart        # 文件管家
    └── agent_page.dart        # 进度提醒（智能体）
```
