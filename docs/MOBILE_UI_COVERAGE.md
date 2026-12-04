# AstrBot Mobile 功能覆盖清单

上游固定在 [AstrBot f37e158](https://github.com/AstrBotDevs/AstrBot/tree/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce)。按用户操作合并 [OpenAPI](https://github.com/AstrBotDevs/AstrBot/blob/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce/openspec/openapi-v1.yaml) 的 249 个路径、334 项操作，对照 [WebUI 路由](https://github.com/AstrBotDevs/AstrBot/blob/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce/dashboard/src/router/MainRoutes.ts) 和 [客户端封装](https://github.com/AstrBotDevs/AstrBot/blob/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce/dashboard/src/api/v1.ts)。主表里的 HTTP 路径都相对于 `/api/v1`。WebSocket 握手按规范里的 GET 计入，具体传输方式在对应行说明。

每项 HTTP 操作只在一个主流程列出，共用页面或调用在对应行交叉引用。Phase 2 验证四标签导航和材质，Phase 3–6 实现表内流程。各验收场景的执行结果见 [Phase 7 回归记录](MOBILE_UI_PHASE_7.md)。

## 概览 · Phase 3

| 上游用户操作 | 移动端入口 | 接口或事件 | 模拟交互 | 验收场景 |
| --- | --- | --- | --- | --- |
| 查看实例状态和运行时长 | 概览 → 实例状态 | `GET /stats/start-time` | 正常运行、单项服务异常及通信中断 | 正常样例显示 7 天 12 小时；断连时显示最后更新时间 |
| 查看消息与 Token 趋势 | 概览 → 今日活动 → 日／周趋势 | `GET /stats`<br>`GET /stats/provider-tokens` | 从时段记录汇总；空样例显示空态 | 展开时段，汇总与首屏 1,284／82.6K 对得上 |
| 查看服务数并跳转 | 概览 → 服务状态 → 对应列表 | 复用管理列表和平台统计接口 | 从管理共用数据派生计数 | 打开平台列表再返回，保留概览位置 |

## 会话 · Phase 4

| 上游用户操作 | 移动端入口 | 接口或事件 | 模拟交互 | 验收场景 |
| --- | --- | --- | --- | --- |
| 新建、搜索、浏览、重命名、删除会话 | 会话 → 会话列表 | `GET /chat/sessions`<br>`GET /chat/sessions/new`<br>`POST /chat/sessions/batch-delete`<br>`GET /chat/sessions/{session_id}`<br>`PATCH /chat/sessions/{session_id}`<br>`DELETE /chat/sessions/{session_id}` | 更新样例标题、排序与筛选 | 新建并重命名，搜索能找到，删除后列表更新 |
| 选择聊天配置和模型 | 会话 → 聊天 → 配置／模型 | `GET /chat/configs`<br>复用管理的提供商列表 | 切换样例配置与模型，下一条回复带新模型 | 切换配置后发送，工具结果可查看模型名 |
| 发送、停止、重连、重试与编辑消息 | 会话 → 聊天 → 输入栏／消息菜单 | `POST /chat`<br>`POST /chat/sessions/{session_id}/stop`<br>`GET /chat/runs/{run_id}/stream`<br>`PATCH /chat/sessions/{session_id}/messages/{message_id}`<br>`POST /chat/sessions/{session_id}/messages/{message_id}/regenerate`<br>HTTP 响应流；停止和重生成有独立请求；旧聊天 WS 与统一 WS 共用同一消息界面 | 脚本化输出文字和工具调用，模拟失败、断线续接和取消 | 发送 → 首段 → 停止 → 重试；重连后无重复片段 |
| 查看和管理消息分支 | 会话 → 聊天 → 消息分支 | `POST /chat/threads`<br>`GET /chat/threads/{thread_id}`<br>`DELETE /chat/threads/{thread_id}`<br>`POST /chat/threads/{thread_id}/messages`<br>分支回复流，关闭时取消 | 从选中消息创建分支，独立回复，可删除 | 分支发送后回主线，主线内容保留 |
| 管理聊天项目和项目会话 | 会话 → 项目 → 项目详情 | `GET /chat/projects`<br>`POST /chat/projects`<br>`GET /chat/projects/{project_id}`<br>`PATCH /chat/projects/{project_id}`<br>`DELETE /chat/projects/{project_id}`<br>`GET /chat/projects/{project_id}/sessions`<br>`POST /chat/projects/{project_id}/sessions/{session_id}`<br>`DELETE /chat/projects/sessions/{session_id}` | 在内存建项目、修改、移动会话 | 把已有会话移入项目再移出，列表同步 |
| 浏览、预览、下载项目文件 | 会话 → 项目 → 工作区文件 | `GET /chat/projects/{project_id}/workspace/files`<br>`GET /chat/projects/{project_id}/workspace/file`<br>`GET /chat/projects/{project_id}/workspace/file/download` | 使用内置样例树和文本 | 进入子目录，预览文件并得到样例导出结果 |
| 录音转写与实时对话 | 会话 → 聊天 → 语音／实时对话 | `POST /chat/transcriptions`<br>`GET /live-chat/ws`<br>`GET /unified-chat/ws`<br>`GET /chat/ws`<br>实时模式使用 live WS，文本可用统一 WS；chat WS 是兼容入口 | 内置转写与语音片段，演示连接、插话和停止 | 无需麦克风即可发起，退出后事件停止 |
| 上传附件与查看附件 | 会话 → 聊天 → 附件／消息媒体 | `POST /files`<br>`POST /files/upload/init`<br>`POST /files/upload/chunk`<br>`POST /files/upload/complete`<br>`POST /files/upload/abort`<br>`POST /files/upload/status`<br>`POST /file`<br>`GET /file`<br>`GET /files/content`<br>`GET /files/tokens/{file_token}`<br>`GET /files/{attachment_id}`<br>`DELETE /files/{attachment_id}`<br>`GET /files/{attachment_id}/content`<br>普通上传与分块共享入口；init、chunk、complete、abort、status 为一次上传的不同环节；单数 /file 为 Open API 客户端入口 | 选本地样例，按块报告进度，支持取消、重试、打开与移除 | 上传过半取消，重试后可在消息中打开样例附件 |
| 浏览、筛选和编辑历史记录 | 会话 → 历史会话 → 明细 | `GET /conversations`<br>`GET /conversations/filter-options`<br>`GET /conversations/{conversation_id}`<br>`PATCH /conversations/{conversation_id}`<br>`PUT /conversations/{conversation_id}/messages` | 按平台、发送者筛选，支持改标题和替换消息 | 编辑历史消息后重开，内容和筛选仍正确 |
| 删除或导出历史记录 | 会话 → 历史会话 → 批量操作 | `POST /conversations/batch-delete`<br>`DELETE /conversations/{conversation_id}`<br>`POST /conversations/export` | 可取消删除，生成内置格式的导出结果 | 一次导出两条，再删除一条，其他记录保留 |
| 打开聊天消息里的插件卡片 | 会话 → 聊天 → 消息卡片 | `GET /chat/views/{view_id}`<br>`POST /chat/views/{view_id}/actions`<br>`GET /chat/views/{view_id}/actions/{interaction_id}`<br>动作可流式返回，按 interaction ID 查询结果；Bridge 详见动态入口 | 加载随包样例，执行动作并显示进行中和结果 | 打开卡片 → 执行 → 回到消息；重开可恢复结果 |
| 打开聊天工作台 | 会话 → 聊天 → 工作台／消息详情 | `GET /chat/workbench/views`<br>`GET /chat/workbench/views/{plugin_name}/{view_name}`<br>动态入口按插件名与 view name 寻址 | 从常驻入口或消息打开同一内置视图，可回填草稿 | 从工作台回填内容，退出后草稿仍在 |

## 管理 · Phase 5

| 上游用户操作 | 移动端入口 | 接口或事件 | 模拟交互 | 验收场景 |
| --- | --- | --- | --- | --- |
| 查看或创建消息平台，查看统计 | 管理 → 消息平台；概览服务状态复用 | `GET /bot-types`<br>`GET /bots`<br>`POST /bots`<br>`GET /bots/stats` | 展示类型、状态和编辑模板 | 空样例新增平台，管理与概览同时更新在线数 |
| 注册平台、授权与查看 Webhook | 管理 → 消息平台 → 注册与连接信息 | `POST /bot-types/{bot_type}/registration`<br>`GET /webhooks/platforms/{webhook_uuid}`<br>`POST /webhooks/platforms/{webhook_uuid}`<br>Webhook 的 GET 验证和 POST 投递由外部平台执行；手机展示和复制地址 | 展示虚构授权／回调信息，由样例注入验证与消息事件 | 复制样例回调地址，收到模拟回调后状态更新 |
| 查看、编辑、测试、启停或删除平台 | 管理 → 消息平台 → 平台详情 | `GET /bots/by-id`<br>`PUT /bots/by-id`<br>`DELETE /bots/by-id`<br>`PATCH /bots/enabled`<br>`POST /bots/test`<br>`GET /bots/{bot_id}`<br>`PUT /bots/{bot_id}`<br>`DELETE /bots/{bot_id}`<br>`PATCH /bots/{bot_id}/enabled`<br>`POST /bots/{bot_id}/test` | 展示虚构配置，脚本化连接测试，可取消删除 | 测试失败再成功，停用后概览在线数减少 |
| 通过消息平台发测试消息 | 管理 → 消息平台 → 连接测试 | `POST /im/messages`<br>`GET /im/bots`<br>IM Open API 作为平台集成路径核对；WebUI 平台测试读取对应 bot 测试接口 | 选内置平台和接收方，返回样例投递结果 | 测试结果能区分成功和平台离线 |
| 浏览与编辑模型源 | 管理 → 模型提供商 → 模型源 | `GET /providers/schema`<br>`GET /provider-sources`<br>`POST /provider-sources`<br>`GET /provider-sources/by-id`<br>`PUT /provider-sources/by-id`<br>`DELETE /provider-sources/by-id`<br>`GET /provider-sources/models`<br>`GET /provider-sources/providers`<br>`POST /provider-sources/providers`<br>`GET /provider-sources/{source_id}`<br>`PUT /provider-sources/{source_id}`<br>`DELETE /provider-sources/{source_id}`<br>`GET /provider-sources/{source_id}/models`<br>`GET /provider-sources/{source_id}/providers`<br>`POST /provider-sources/{source_id}/providers` | 显示编辑表单与远端模型的本地样本 | 新建模型源 → 列出样例模型 → 加入提供商 |
| 浏览、配置、测试和启停提供商 | 管理 → 模型提供商 → 详情；概览复用 | `GET /providers`<br>`POST /providers`<br>`GET /providers/by-id`<br>`PUT /providers/by-id`<br>`DELETE /providers/by-id`<br>`PATCH /providers/enabled`<br>`POST /providers/test`<br>`POST /providers/embedding-dimension`<br>`GET /providers/{provider_id}`<br>`PUT /providers/{provider_id}`<br>`DELETE /providers/{provider_id}`<br>`PATCH /providers/{provider_id}/enabled`<br>`POST /providers/{provider_id}/test`<br>`POST /providers/{provider_id}/embedding-dimension` | 按类型展示样例，可模拟响应和嵌入维度 | 测试嵌入模型，停用后可用数减少 |
| 管理配置文件 | 管理 → 配置文件 → 实例配置 | `GET /config-profiles/schema`<br>`GET /config-profiles`<br>`POST /config-profiles`<br>`GET /config-profiles/{config_id}`<br>`PUT /config-profiles/{config_id}`<br>`PATCH /config-profiles/{config_id}`<br>`DELETE /config-profiles/{config_id}` | 在内存新增、改名、编辑和删除 | 修改字段后保存，重开详情显示新值 |
| 配置文件与会话路由映射 | 管理 → 配置文件 → 会话映射 | `GET /config-routes`<br>`PUT /config-routes`<br>`PUT /config-routes/{umo}`<br>`DELETE /config-routes/{umo}` | 样例会话可追加、替换或移除映射 | 修改一个会话归属，查看生效配置 |
| 编辑会话覆盖、规则与分组 | 管理 → 会话映射 → 会话规则／分组 | `GET /sessions/active-umos`<br>`GET /sessions/senders`<br>`GET /sessions/overrides`<br>`GET /sessions/rules`<br>`POST /sessions/rules`<br>`POST /sessions/rules/delete`<br>`GET /session-groups`<br>`POST /session-groups`<br>`PUT /session-groups/{group_id}`<br>`DELETE /session-groups/{group_id}` | 列出样例会话、发送者、按组生效的规则 | 创建组并绑定会话，删除覆盖后恢复原配置 |
| 浏览与管理人格和文件夹 | 管理 → 人格 → 人格树 | `GET /personas/tree`<br>`GET /personas`<br>`POST /personas`<br>`GET /personas/by-id`<br>`PUT /personas/by-id`<br>`DELETE /personas/by-id`<br>`GET /personas/{persona_id}`<br>`PUT /personas/{persona_id}`<br>`DELETE /personas/{persona_id}`<br>`GET /persona-folders`<br>`POST /persona-folders`<br>`PUT /persona-folders/{folder_id}`<br>`DELETE /persona-folders/{folder_id}`<br>`POST /personas/move`<br>`POST /personas/reorder` | 管理样例人格、文件夹、移动与排序 | 移动人格到另一文件夹后重开，顺序仍正确 |
| 维护子代理和运行时 | 管理 → 子代理 → 代理详情 | `GET /agent-configs`<br>`POST /agent-configs`<br>`GET /agent-configs/{config_id}`<br>`PUT /agent-configs/{config_id}`<br>`DELETE /agent-configs/{config_id}`<br>`GET /agent-runtimes` | 选择内置运行时，校验配置并更新代理 | 新建代理后改用另一运行时并重开 |
| 查看、新建、修改和删除知识库 | 管理 → 知识库 → 列表／设置 | `GET /knowledge-bases`<br>`POST /knowledge-bases`<br>`GET /knowledge-bases/{kb_id}`<br>`PUT /knowledge-bases/{kb_id}`<br>`DELETE /knowledge-bases/{kb_id}`<br>`GET /knowledge-bases/{kb_id}/stats` | 展示统计、嵌入模型和样例库 | 新增知识库后返回列表，空库显示零文档 |
| 导入、查看、删除知识文档 | 管理 → 知识库 → 文档 | `GET /knowledge-bases/{kb_id}/documents`<br>`POST /knowledge-bases/{kb_id}/documents`<br>`POST /knowledge-bases/{kb_id}/documents/import`<br>`POST /knowledge-bases/{kb_id}/documents/import-url`<br>`GET /knowledge-bases/{kb_id}/documents/{document_id}`<br>`DELETE /knowledge-bases/{kb_id}/documents/{document_id}`<br>`GET /knowledge-bases/tasks/{task_id}` | 以样例文件、批量或链接方式导入，按事件更新任务进度 | 导入 → 处理中 → 完成 → 文档详情 |
| 查看分块、删除分块、检索 | 管理 → 知识库 → 文档详情／检索 | `GET /knowledge-bases/{kb_id}/chunks`<br>`DELETE /knowledge-bases/{kb_id}/chunks/{chunk_id}`<br>`POST /knowledge-bases/{kb_id}/retrieve` | 用样本文档呈现正文、命中分块和分数 | 检索后打开命中文档，删除一个分块再查 |
| 管理和执行计划任务 | 管理 → 计划任务 | `GET /cron/jobs`<br>`POST /cron/jobs`<br>`PATCH /cron/jobs/{job_id}`<br>`DELETE /cron/jobs/{job_id}`<br>`POST /cron/jobs/{job_id}/run` | 编辑样例表达式、启停、立即运行 | 立即运行后看到模拟日志；禁用后不再排期 |
| 浏览插件市场和分类 | 管理 → 扩展 → 插件市场 | `GET /plugins/market`<br>`GET /plugins/market/categories` | 搜索、切换分类、查看内置详情 | 按类别筛选，进入插件详情后可返回原结果 |
| 配置插件市场源 | 管理 → 插件市场 → 市场源 | `GET /plugin-sources`<br>`POST /plugin-sources`<br>`PUT /plugin-sources`<br>`DELETE /plugin-sources/{source_id}`<br>`DELETE /plugin-sources/by-id` | 增删或重排样例源 | 切换源后显示相应插件样例 |
| 检查兼容性与安装插件 | 管理 → 插件市场／已安装 → 安装 | `POST /plugins/version-support/check`<br>`POST /plugins/validate/repo`<br>`POST /plugins/install/github`<br>`POST /plugins/install/git`<br>`POST /plugins/install/url`<br>`POST /plugins/install/upload` | 从市场、GitHub、Git、URL 或本地样例安装 | 无效源提示失败，成功后出现于已安装列表 |
| 查看、启停、重载、更新或卸载插件 | 管理 → 扩展 → 已安装 | `GET /plugins`<br>`GET /plugins/by-id`<br>`DELETE /plugins/by-id`<br>`POST /plugins/reload`<br>`PATCH /plugins/enabled`<br>`GET /plugins/{plugin_id}`<br>`DELETE /plugins/{plugin_id}`<br>`POST /plugins/{plugin_id}/reload`<br>`POST /plugins/{plugin_id}/source`<br>`PATCH /plugins/{plugin_id}/enabled`<br>`POST /plugins/{plugin_id}/update`<br>`POST /plugins/update` | 在内存维护启用标记、版本、来源和删除结果 | 启用停用插件后概览从 12 变为 13；取消卸载后状态保留 |
| 查看与修复加载失败的插件 | 管理 → 已安装 → 加载失败 | `GET /plugins/failed`<br>`DELETE /plugins/failed/{plugin_id}`<br>`POST /plugins/failed/{plugin_id}/reload` | 载入错误样例，提供重载和移除 | 重载成功后从失败列表移入已安装 |
| 查看插件说明、变更和配置 | 管理 → 插件详情 → 说明／配置 | `GET /plugins/config`<br>`PUT /plugins/config`<br>`GET /plugins/config/schema`<br>`GET /plugins/config-files`<br>`POST /plugins/config-files`<br>`DELETE /plugins/config-files`<br>`GET /plugins/readme`<br>`GET /plugins/changelog`<br>`GET /plugins/{plugin_id}/config`<br>`PUT /plugins/{plugin_id}/config`<br>`PUT /plugins/{plugin_id}/log-level`<br>`GET /plugins/{plugin_id}/config/schema`<br>`GET /plugins/{plugin_id}/config-files/{config_key}`<br>`POST /plugins/{plugin_id}/config-files/{config_key}`<br>`DELETE /plugins/{plugin_id}/config-files`<br>`GET /plugins/{plugin_id}/readme`<br>`GET /plugins/{plugin_id}/changelog` | 显示本地 README、变更、字段模板、日志级别和样例附件 | 编辑配置与日志级别后重开；上传并移除一个配置文件 |
| 使用独立插件页面 | 管理 → 扩展 → 插件视图；旧知识库作为动态入口 | `GET /plugins/views`<br>`GET /plugins/pages`<br>`GET /plugins/view`<br>`GET /plugins/page`<br>`GET /plugins/{plugin_id}/views`<br>`GET /plugins/{plugin_id}/pages`<br>`GET /plugins/{plugin_id}/views/{view_name}`<br>`GET /plugins/{plugin_id}/pages/{view_name}`<br>`GET /plugins/{plugin_id}/views/{view_name}/_t/{token}/{asset_path}`<br>`GET /plugins/page-bridge-sdk.js`<br>`GET /plugins/extensions/{plugin_path}`<br>`POST /plugins/extensions/{plugin_path}`<br>`PUT /plugins/extensions/{plugin_path}`<br>`PATCH /plugins/extensions/{plugin_path}`<br>`DELETE /plugins/extensions/{plugin_path}`<br>动态路径、旧知识库和 Bridge 事件详见动态入口 | 列出样例视图，打开后用内置资源和桥接响应 | 从已安装插件打开页面，执行样例操作后返回 |
| 管理插件命令和冲突 | 管理 → 扩展 → 命令 | `GET /commands`<br>`PATCH /commands/{command_id}`<br>`GET /commands/conflicts` | 列出冲突的样例命令，可改名、禁用或更新权限 | 变更后冲突面板按新状态计算 |
| 管理工具开关与权限 | 管理 → 扩展 → 工具 | `GET /tools`<br>`PATCH /tools/{tool_id}/enabled`<br>`PATCH /tools/{tool_id}/permission` | 切换样例工具，设置管理员或成员权限 | 工具停用后，聊天样例里不可选 |
| 管理、测试和同步 MCP 服务 | 管理 → 扩展 → MCP | `GET /mcp/servers`<br>`POST /mcp/servers`<br>`PUT /mcp/servers/by-name`<br>`DELETE /mcp/servers/by-name`<br>`PATCH /mcp/servers/enabled`<br>`POST /mcp/servers/test`<br>`PUT /mcp/servers/{server_name}`<br>`DELETE /mcp/servers/{server_name}`<br>`PATCH /mcp/servers/{server_name}/enabled`<br>`POST /mcp/servers/{server_name}/test`<br>`POST /mcp/providers/modelscope/sync` | 编辑样例连接，模拟测试和 ModelScope 同步 | 测试失败可重试，同步后列表显示新条目 |
| 导入、启停和编辑 Skills | 管理 → 扩展 → Skills → 文件 | `GET /skills`<br>`POST /skills`<br>`POST /skills/batch`<br>`PATCH /skills/by-name`<br>`DELETE /skills/by-name`<br>`GET /skills/archive`<br>`GET /skills/files`<br>`GET /skills/file`<br>`PUT /skills/file`<br>`PATCH /skills/{skill_name}`<br>`DELETE /skills/{skill_name}`<br>`GET /skills/{skill_name}/archive`<br>`GET /skills/{skill_name}/files`<br>`GET /skills/{skill_name}/files/{file_path}`<br>`PUT /skills/{skill_name}/files/{file_path}` | 导入样例包、浏览和编辑文档，提供下载与删除 | 批量导入后打开文件，保存编辑，再导出样例包 |
| 管理 Neo Skills 候选和发布 | 管理 → Skills → 候选／发布 | `GET /skills/neo/candidates`<br>`GET /skills/neo/releases`<br>`GET /skills/neo/payload`<br>`POST /skills/neo/evaluate`<br>`POST /skills/neo/promote`<br>`POST /skills/neo/rollback`<br>`POST /skills/neo/sync`<br>`POST /skills/neo/candidates/delete`<br>`POST /skills/neo/releases/delete` | 模拟评估、晋升、同步、回滚与清理 | 评估候选并晋升，回滚后显示旧版本 |
| 编辑文转图模板 | 管理 → 文转图 → 模板详情 | `GET /t2i/templates`<br>`POST /t2i/templates`<br>`GET /t2i/templates/active`<br>`PUT /t2i/templates/active`<br>`POST /t2i/templates/default/reset`<br>`GET /t2i/templates/{name}`<br>`PUT /t2i/templates/{name}`<br>`DELETE /t2i/templates/{name}` | 以内置内容预览、启用、编辑、恢复默认 | 激活样例模板，重置后默认模板生效 |
| 查看统计明细 | 管理 → 运行记录 → 统计 | 复用概览 GET /stats 与 GET /stats/provider-tokens，平台列表提供筛选 | 展示概览相同的时间序列，并按来源／平台筛选 | 选定时段的合计与概览一致 |
| 浏览、筛选、导出日志 | 管理 → 运行记录 → 日志；设置诊断复用导出 | `GET /logs/live`<br>`GET /logs/history`<br>`GET /logs/export`<br>live 为 SSE，历史用于首屏种子 | 重放样例日志，按等级和搜索过滤 | 实时事件只出现一次；导出样例包含筛选区间 |
| 查看 Trace 与调整采集设置 | 管理 → 运行记录 → Trace | `GET /trace/history`<br>`GET /trace/{trace_id}`<br>`GET /trace/settings`<br>`PUT /trace/settings`<br>复用 logs/live SSE 中的 Trace 通知 | 由样例日志事件触发 Trace 更新，展示 spans | 打开错误 Trace 检查模型和插件调用；采集开关可回读 |

## 设置 · Phase 6

| 上游用户操作 | 移动端入口 | 接口或事件 | 模拟交互 | 验收场景 |
| --- | --- | --- | --- | --- |
| 本机外观、交互和无障碍 | 设置 → 外观与交互 | 本机偏好，Phase 2 验收基础材质与减少动态效果 | 内存切换跟随系统／浅色／深色、透明度等偏好 | 在详情和弹层切换系统主题，两处同步 |
| 管理 SSH 连接、指纹和本机配置 | 设置 → 服务器与账号 → 服务器连接 | 正式入口的连接存储和 SSH 生命周期为后续对照 | 用虚构主机模拟验证、拒绝指纹、断开、清除与重试 | 拒绝指纹不建立模拟连接；清除演示配置后可重建 |
| 首次设置、登录、退出、管理账号 | 设置 → 服务器与账号 → 账号 | `POST /auth/login`<br>`POST /auth/logout`<br>`GET /auth/setup-status`<br>`POST /auth/setup`<br>`PATCH /auth/account` | 模拟首次初始化、密码错误和登出 | 初始化后登录，退出再打开返回会话前的入口 |
| 设置与恢复双重验证 | 设置 → 账号 → 双重验证 | `POST /auth/totp/setup`<br>`POST /auth/totp/recovery` | 内置二维码占位数据和虚构恢复码 | 正确码启用成功；错误码可重试；用样例恢复码找回 |
| 管理 API 密钥 | 设置 → 账号 → API 密钥 | `GET /api-keys`<br>`POST /api-keys`<br>`POST /api-keys/{key_id}/revoke`<br>`DELETE /api-keys/{key_id}` | 签发虚构密钥，模拟复制、吊销、删除 | 吊销后显示失效，取消删除后记录保留 |
| 编辑系统配置 | 设置 → 系统与维护 → 系统设置 | `GET /system-config/schema`<br>`GET /system-config`<br>`PUT /system-config`<br>`GET /system-config/runtime` | 使用字段模板和本地运行时信息 | 修改并保存，重新进入可见；取消保留原数据 |
| 查看首启公告、版本与变更 | 设置 → 关于；首启场景由同一公告驱动 | `GET /stats/version`<br>`GET /stats/versions`<br>`GET /stats/first-notice`<br>`GET /changelogs`<br>`GET /changelogs/{version}` | 用内置文本展示公告、可用版本与变更 | 首次显示公告，关闭后可从关于重开 |
| 测试镜像或代理 | 设置 → 系统设置 → 网络与镜像 | `POST /stats/ghproxy/test`<br>`POST /stats/pypi-index/test`<br>`POST /stats/pypi-index/speed`<br>`POST /stats/ghproxy/speed` | 使用样例连通结果与延迟 | 先失败再换源，成功后显示测量值 |
| 查看和清理占用，导出诊断 | 设置 → 系统与维护 → 存储／诊断 | `GET /stats/storage`<br>`POST /stats/storage/cleanup`<br>共用管理的日志导出 | 用样例查看日志、缓存等占用，确认后更新 | 清理前可取消，确认后对应占用减少 |
| 创建、下载、重命名、删除备份 | 设置 → 系统与维护 → 备份 | `GET /backups`<br>`POST /backups`<br>`GET /backups/tasks/{task_id}`<br>`GET /backups/{filename}`<br>`PATCH /backups/{filename}`<br>`DELETE /backups/{filename}` | 本地进度、样例档案与列表管理 | 备份完成后重命名，再下载样例结果 |
| 上传、校验、恢复备份 | 设置 → 备份 → 恢复 | `POST /backups/upload`<br>`POST /backups/upload/init`<br>`POST /backups/upload/chunk`<br>`POST /backups/upload/complete`<br>`POST /backups/upload/abort`<br>`POST /backups/upload/status`<br>`POST /backups/{filename}/check`<br>`POST /backups/{filename}/import`<br>分块 init、chunk、complete、abort、status 与普通上传共用交互；进度共用备份任务 | 进度事件模拟分块、取消、比较和恢复 | 选备份 → 校验 → 取消恢复；再次确认后展示结果 |
| 检查更新、更新核心／面板与安装 Python 依赖 | 设置 → 系统与维护 → 更新 | `GET /updates/check`<br>`GET /updates/releases`<br>`POST /updates/core`<br>`POST /updates/dashboard`<br>`GET /updates/progress/{task_id}`<br>`POST /pip/install` | 样例发布记录、进行中、失败与重试 | 更新失败后重试成功，显示新版本 |
| 重启以及升级恢复 | 设置 → 系统与维护 → 重启／升级恢复 | `POST /system/restart`<br>复用启动时间、初始化状态、核心版本；升级恢复使用临时恢复令牌 | 确认后模拟断线和恢复，再次进入可用 | 取消保持连接；确认后按序显示重启和恢复 |

## 路由与接口兼容

以下路径复用主表中的流程。验收时用相同样例核对入口、选中的对象和操作结果。上游客户端对部分对象优先使用查询参数形式，以保留含斜杠等特殊字符的标识。

| 上游入口／旧路径 | 当前路径或接口 | 移动端归属与验收 | Phase |
| --- | --- | --- | --- |
| /main、/、/welcome | 首页欢迎页 | 打开概览，默认正常样例 | 3 |
| /data、/dashboard/default、/observability | /data/statistics；/data 会记住上次的统计、历史、日志或 Trace 标签 | 管理 → 运行记录，映射到对应分组；概览的活动可直达趋势 | 3、5 |
| /conversation、/data/conversations/legacy | /data/conversations；legacy 仍有独立上游页面 | 会话 → 历史会话；用相同过滤条件查阅、编辑、导出 | 4 |
| /console、/trace | /data/logs、/data/trace | 分别进入日志、Trace，打开指定样例 | 5 |
| /chat、/chat/:conversationId、/chatbox、/chatbox/:conversationId | 完整聊天和独立聊天窗口 | 会话 → 聊天；用会话 ID 打开同一记录 | 4 |
| /normal、/session-management | /config、/config?scope=sessions | 分别进入配置文件、会话映射 | 5 |
| /system | /settings#system-config | 设置 → 系统设置 | 6 |
| /auth/login、/auth/setup、/about | 登录、初始化、关于 | 设置 → 账号／关于；初始化样例能重新进入登录 | 6 |
| /extension，含 #market、#mcp、#skills、#components | /extension/plugins、/extension/plugins/market、/extension/mcp、/extension/skills、/extension/components | 管理 → 扩展；进入相应列表 | 5 |
| /extension/market、/extension-marketplace | /extension/plugins/market | 插件市场；两条旧链接进入同一列表 | 5 |
| /extension/:pluginId、/extension/:pluginId#market、/extension/market/:pluginId | /extension/plugins/:pluginId 或 /extension/plugins/market/:pluginId；已安装的 #plugin-components 保留 | 打开相同插件和相应详情区 | 5 |
| /plugin-page/:pluginName/:pageName | /plugin-view/:pluginName/:pageName，保留查询参数 | 打开同一插件视图 | 5 |
| bot、模型源、提供商、插件及插件源的 by-id 或查询参数形式 | 同对象的路径参数形式，具体方法见主表 | 具有特殊字符的样例 ID 两种形式均映射到同一对象 | 5 |
| 人格／MCP 的 by-id、by-name 与路径参数形式；Skills 的 by-name、archive、files、file 与路径形式 | 对应对象的路径参数接口 | 编辑或导出同一样例；包含斜杠时保留原始标识 | 5 |
| /plugins 下旧 pages、page 路径以及查询参数形式 | /plugins/{plugin_id}/views 与 /plugins/{plugin_id}/views/{view_name} | 插件视图列表和详情指向同一项 | 5 |
| /api/plugin/page/bridge-sdk.js | /api/v1/plugins/page-bridge-sdk.js；WebUI 消息卡片仍引用旧脚本 | 用内置桥接样例启动同一张卡片 | 4、5 |
| /api/auth/{login,logout,setup-status,setup,totp/setup,totp/recovery,account/edit} | 同名 v1 接口；account/edit 对应 PATCH /auth/account | 两组样例结果分别进入登录、初始化、双重验证或账号编辑 | 6 |
| /api/update/{check,releases,do,dashboard,progress,pip-install} | v1 的 /updates/* 与 /pip/install，do 对应 POST /updates/core | 同一更新流程处理版本、进度和失败重试 | 6 |
| /api/stat/{version,versions,test-ghproxy-connection,start-time,restart-core} | v1 的 /stats/version、/stats/versions、/stats/ghproxy/test、/stats/start-time、/system/restart | 同一版本查询、网络测试、实例状态和重启反馈 | 3、6 |
| astrbot-upgrade-recovery 浏览器事件／短期恢复令牌 | 客户端升级恢复弹窗调用初始化状态、启动时间、版本和重启 | 更新中断触发恢复提示，完成后重新进入样例登录 | 6 |

## 动态入口与客户端事件

| 上游用户操作 | 移动端入口 | 接口或事件 | 模拟交互 | 验收场景 | Phase |
| --- | --- | --- | --- | --- | --- |
| 消息卡片操作和恢复交互状态 | 会话 → 消息 → 插件卡片 | /chat/views/{view_id}、actions、interaction ID；宿主桥接聊天动作及结果流 | 用内置卡片更新字段并追加两段反馈 | 打开 → 执行 → 再打开，保留样例结果 | 4 |
| 常驻或从消息／工具打开工作台 | 会话 → 工作台；消息中的工具结果 | /chat/workbench/views；插件 ID 与 view name，支持回填、发送及视图本地偏好 | 打开内置视图，回填草稿、返回聊天 | 关闭视图后能看到草稿；切换后恢复视图样例偏好 | 4 |
| 启动侧栏生成的插件页面 | 管理 → 扩展 → 插件视图 | 插件声明的视图；令牌资产；Bridge 主题、上下文、API 请求、上传、下载及 SSE | 提供内置视图、静态资源和脚本化 SSE | 选择视图后能加载资源、执行动作、返回和切换主题 | 5 |
| 使用旧 Alkaid 知识库 | 管理 → 扩展 → 插件视图 → Alkaid 知识库样例 | /alkaid/knowledge-base；/plugins/extensions/alkaid/kb 下的 collections、create_collection、collection/add_file、collection/search、collection/delete | 内置插件页使用独立的样例集合和文档，复用知识库的导入与检索组件 | 创建集合 → 导入样例文档 → 查询 → 删除集合 | 5、7 |
| 断线恢复、消息分段和工具调用 | 会话 → 聊天与分支 → 回复 | 流式 HTTP／统一 WS；消息增量、工具调用、终止、续接游标 | 模拟时钟推进脚本，收集同一 run 的事件 | 部分回复后停止；重试并打开工具结果；续接无重复 | 4 |
| 文本输入、草稿、文件操作和搜索 | 会话 → 聊天／工作区／历史 | 客户端草稿和筛选；文件预览、取消下载／上传；移动端不需要独立聊天窗口 | 切页保留草稿，以内置文件模拟上传进度和预览 | 键盘出现时发送按钮可用，切标签回来内容一致 | 4 |
| 实时查看日志和 Trace | 管理 → 运行记录 | SSE 历史接力、实时事件、Trace 到达与详情查询 | 用同一批内置事件驱动日志和 Trace | 一次事件同时出现在筛选日志和关联 Trace，详情展开正确 | 5 |

动态插件能力对照上游 [插件视图总览](https://github.com/AstrBotDevs/AstrBot/blob/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce/docs/zh/dev/star/guides/plugin-views/index.md)、[Bridge](https://github.com/AstrBotDevs/AstrBot/blob/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce/docs/zh/dev/star/guides/plugin-views/bridge.md) 与 [Web API](https://github.com/AstrBotDevs/AstrBot/blob/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce/docs/zh/dev/star/guides/plugin-views/web-api.md)。实际可注册的页面、资产和插件自定义路由由安装的插件决定。
