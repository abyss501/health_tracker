# AI 使用说明

本作品在开发过程中使用了 AI 编程助手（代码生成、提示词设计、排错建议），并调用通义千问 qwen-turbo 作为应用运行时的 AI 引擎。以下如实说明两部分的使用范围、提示词策略与本人承担的验证修改工作，与《作品说明文档》第 7 板块一致。

## 一、开发期：AI 参与生成的内容

| 内容 | AI 生成部分 | 本人判断与修改 |
| --- | --- | --- |
| 数据库设计 | 六表 schema 初稿、CRUD 方法骨架 | 核对课程要求的字段（type/priority/location 等），确认删除事务时级联删除步骤与材料，明确"异常不吞掉"原则 |
| 文档解析服务 | document_parser.dart 的 PDF/DOCX/PPTX/TXT 分支 | 指定 archive+xml 解包 w:t / a:t 节点的方案；补齐空文本、损坏文件的友好报错 |
| AI 服务 | ai_service.dart 的三个提示词与 JSON 归一化代码 | 要求"只输出 JSON、默认 23:59、ambiguous 澄清"等规则；补充密钥占位校验与状态码异常 |
| 页面实现 | 各页面布局骨架、卡片样式 | 统一 teal/圆角12/间距16 视觉规范；所有空状态、错误卡片、重试逻辑逐页过一遍；确认无假按钮 |
| 打包排错 | 定位中文用户名路径导致 ninja 报错的思路 | 本人执行：固定 PUB_CACHE/GRADLE_USER_HOME 到 D 盘英文路径；gradle.properties 关闭 Kotlin 增量编译、加大内存；flutter clean 后重建成功 |
| 依赖适配 | file_picker 13.x 新 API 的用法说明 | 按 pub_cache 中包源码核对：13.x 的 `pickFiles` 为静态方法、默认多选、无 `allowMultiple` 参数——AI 初稿写的 `allowMultiple: true` 编译报错，本人按源码修正 |

## 二、运行期：应用内 AI 流程的提示词策略

模型：qwen-turbo（阿里云百炼，OpenAI 兼容接口 `compatible-mode/v1/chat/completions`），超时 20 秒，输入截取前 6000 字。

1. **口头通知/文档解析（parseNoticeOrDocument）**：系统提示词采用"角色 + 输出约束 + JSON 格式 + 5 条规则"四段式：
   - 角色：大学生的个人事务助手；
   - 约束：只输出 JSON 对象，不要解释、不要 markdown 代码块；
   - 格式：`{"items":[{"type","course","title","deadline","location","priority","submit_format","submit_platform","summary","materials","steps","ambiguous","clarify_question"}]}`；
   - 规则：一条通知多事务全部识别；结合今天日期推算"明天/下周/下周三/周五/尽快"等模糊时间，无法确定则 `ambiguous=true` 并写 `clarify_question`；deadline 默认 23:59；类型判定（作业/会议/生活）；优先级判定（高/中/低）。
2. **进度拆解（splitSteps）**：输入课程/标题/截止/格式/平台/备注，要求输出 4~6 步 JSON 数组。
3. **文件分类（classifyFiles）**：输入文件名列表与今天日期，要求输出 `original_name/course/new_name/category`，强调保留扩展名、不编造原文件名。

**稳健性设计**：返回内容先清理 ```json 代码块再 jsonDecode；解析失败统一抛"AI返回内容无法解析，请重试"；SocketException/超时转"网络连接失败，请检查网络后重试"；密钥为空或占位时抛"未配置AI密钥，请先在secrets.dart中填写"。

## 三、本人判断、验证与修改

- 所有 AI 生成的代码均经本人逐文件审阅后提交；`flutter analyze` 修到 0 问题、`flutter test` 通过后才算完成；
- 业务规则由本人定义：三类冲突（单日超过 max_tasks_per_day；中/高优先级间隔 < buffer_minutes；会议与高优先级作业同日间隔 ≤ 2 小时）、顺延方向（生活/低优先级先动）、撤销快照机制；
- AI 输出在 UI 层全部视为"建议"：导入事务必须用户确认（ambiguous 项强制确认/改时间）才能入库；文件归档先预览建议再确认复制；冲突调整前弹确认框且写入 undo_records 可撤销；
- 密钥安全：真实千问 Key 仅存放在 `lib/secrets.dart`（已被 .gitignore 忽略，不进版本库），仓库内提供 `secrets.example.dart` 占位模板；
- 真机验收场景由本人设计并执行：模糊时间澄清、冲突消解与撤销、延期 1 天、材料缺失提醒、多格式文件归档、断网提示等（见 README 测试场景）。
