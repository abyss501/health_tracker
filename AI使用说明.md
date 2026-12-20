# AI 使用说明

本作品在开发期使用 AI 编程助手，在运行期调用通义千问 qwen-turbo。以下说明两部分的使用范围、提示词策略与本人承担的判断与验证，与《作品说明文档》第 7 板块一致。

## 一、开发期：AI 参与生成的内容

| 内容 | AI 生成部分 | 本人判断与修改 |
| --- | --- | --- |
| 森系视觉 | 配色表、圆角/间距/阴影常量、ThemeData 配置初稿 | 按"奶白 #FAF7F2 + 草木绿 #8FB996 + 深绿文字 #2F4F3E"逐项核对；确定标签五色语义；统一圆角 18、间距 16 |
| 小猫插画 | CustomPainter 绘制圆脸猫、耳朵、腮红、小饭碗、叶片的路径代码 | 调整曲线控制点让线条圆润、低饱和；增加浮动循环动画与 `sleepy/showBowl` 参数；确认无任何图片资源依赖 |
| 动效系统 | StaggeredEntry / SenPress / SenPulseLoading / 圆环 / 分段切换实现 | 指定动效清单（页面切换、错峰入场、按压 0.96、弹性导航、扫角、打勾缩放、周历淡入）；统一使用内置动画，不引入第三方动画库 |
| 数据库 | 十表 schema、v1→v2 迁移脚本、各表 CRUD | 确认 `PRAGMA table_info` + `ALTER TABLE` 兼容旧数据；明确"异常不吞掉"；补齐记账汇总、今日专注等聚合查询 |
| 智能体 | parseAgentInstruction 提示词、执行链路与日志结构 | 定义四类意图（作业/会议/生活/提醒）+ 记账 + tool_plan 的 JSON 契约；要求金额自然语言抽取；增加执行失败回滚与撤销快照 |
| 页面重构 | 首页折叠分区、后台管理、智能体·文件合并页结构 | 逐页核对空状态、加载、错误重试；确认折叠阈值（每象限 2 条、时间轴 3 条、材料 3 条、倒计时 3 个）与三 Tab 导航不丢失原有入口 |
| 多主题系统 | `AppPalette` 四套配色表、`AppThemeBuilder`、自定义主色推导 | 确定 4 套主题的语义色（背景/卡片/主色/深色/四类标签/完成/描边/3D 阴影）；要求所有页面统一从 `ThemeController` 取色，切换即时生效 |
| 后端与同步 | FastAPI 路由、SQLite schema、CORS、管理后台单页与 Flutter 客户端方法初稿 | 确定 8 张同步表字段、事务化覆盖策略、5 秒超时与中文降级文案；实测上传/下载/主题/统计/清空接口 |
| 显著动效 | Tactile3DStickerButton、FlowerBurst、FloatingNatureBackground、PopSwitcher 实现 | 指定下压 4~6px、阴影 6→1.5px、变深 18%、抖动序列 0→-6→6→-5→5→-3→3→0、粒子 5~8 个与四类形状、漂浮元素数量与呼吸透明度；要求全部受后台开关控制 |
| 动效组件库 | `Bouncy3DButton/StickerCard/ParticleLayer/SectionBox/SpinningFab` 实现 | 指定 3D 下压 2~4px、`Color.lerp` 变深、`easeOutBack` 回弹、`TweenSequence` 抖动、粒子 1 秒淡出且可开关；修复按钮"粒子层 + 点击手势"双触发问题 |
| 素材接入 | `assets/images` 注册、`errorBuilder` 降级逻辑 | 指定 8 张素材的用途（4 背景 + 4 贴纸）；要求缺图时降级为同色系渐变 + 四叶草/蝴蝶/小猫，保证不闪退 |
| 打包排错 | 中文用户名导致 ninja 报错的定位思路 | 本人执行：固定 `PUB_CACHE/GRADLE_USER_HOME` 到 D 盘英文路径；关闭 Kotlin 增量编译、分配 4GB 内存；clean 后重建成功 |

## 二、运行期：提示词策略

模型 `qwen-turbo`（阿里云百炼 OpenAI 兼容接口，后台可切 `qwen-plus`），超时 20 秒，输入截取前 6000 字，统一清理 ```json 代码块后解析。

1. **口头通知/文档解析**：角色 + 只输出 JSON + 字段契约 + 5 条规则（多事务、模糊时间推算、默认 23:59、类型判定、优先级判定）；
2. **智能体指令解析**：
   - 角色：个人事务协同智能体；
   - 输出：`{"intent_summary", "items":[...], "ledgers":[...], "tool_plan":[...]}`；
   - 规则：一句话内多意图全部拆出；"下周三/周五前/尽快"结合今天推算，不确定则 `ambiguous=true` 并给 `clarify_question`；金额抽取为数字；`tool_plan` 只能取 `create_task/create_steps/create_materials/create_ledger/create_reminder/create_countdown`；
3. **进度拆解**：输出 4~6 步 JSON 数组；
4. **文件分类**：输出 `original_name/course/new_name/category`，强调保留扩展名、不编造原名。

**稳健性**：解析失败统一抛"AI返回内容无法解析，请重试"；SocketException/超时转"网络连接失败，请检查网络后重试"；密钥为空或占位时抛"未配置AI密钥，请先在secrets.dart中填写"。

## 三、本人判断、验证与修改

- 业务规则由本人定义：三类冲突（单日超 `max_tasks_per_day`、中/高优先级间隔 < `buffer_minutes`、会议与高优先级作业同日间隔 ≤ 2 小时）、顺延方向（生活/低优先级先动）、撤销快照结构（reschedule 存 deadline、agent 存新建 id）；
- 控制权设计：AI 输出一律作为建议，模糊时间必须人工确认，记账可逐条移除，执行前写快照、执行后可撤销、失败自动回滚；
- 样式与主题语义：打卡三态（变灰/划线/对勾徽标）、着色四模式（固定/详情/分类/优先级）、四套主题与自定义主色/背景色的取值与视觉映射由本人确定，并做成实时预览；
- 架构主次：APK 与本地 SQLite 为主，FastAPI/`/admin` 仅为同步与演示加分；真机 USB 用 `adb reverse tcp:8000 tcp:8000` 后填 `http://127.0.0.1:8000`；
- 后端验收：本机实测 `/health`、`/api/sync/upload`、`/api/sync/download`、`/api/theme`、`/api/admin/stats`、`/api/admin/reset?confirm=true` 均返回 200，未配置 Key 时 `/api/ai/proxy` 返回中文说明；
- 验证方式：`flutter analyze` 0 问题、`flutter test` 全部通过后提交；真机验证模糊时间澄清、冲突顺延与撤销、延期1天、专注计时写入、记账汇总、智能体多意图执行与撤销、断网提示，以及本轮的主题切换即时生效、背景图替换与缺图降级、粒子/抖动/3D 开关、首页折叠展开、三 Tab 与双子页签切换；
- 密钥安全：真实 Key 只存在 `lib/secrets.dart`（已被 .gitignore 忽略），仓库内提供占位模板；不把密钥写入任何文档或截图。

## 四、与课程验收的对应

- AI 是核心流程的一环：口头通知/文档 → 多事务与字段抽取（模型）、模糊时间推算（模型）、步骤拆解（模型）、文件分类命名建议（模型）；文件文本提取、冲突规则、顺延方案、撤销快照、JSON 清理由代码完成，详见《作品说明文档》2.6。
- 密钥可在 App 内「后台管理 → AI 状态」直接填写保存并即时生效（本地 SQLite，界面不回显），也支持回退 `lib/secrets.dart`；
- 断网或接口失败时给出中文提示并保留输入，不产生半成品数据；失败可重试。
- 本人负责的部分：数据表结构与读写、AI 四链路控制流与提示词、冲突与撤销规则、动效开关语义、配色与验收标准；AI 生成的代码逐条运行 `flutter analyze`、`flutter test` 与真机验证后才提交。
