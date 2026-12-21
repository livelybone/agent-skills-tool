# Gemini CLI 中的工具对照

先核对当前工具列表。旧文档里的读写操作可对应 `read_file`、`replace` 或 `write_file`，
搜索可对应 `grep_search` 和 `glob`，命令执行可对应 `run_shell_command`。
若客户端提供 `activate_skill`，用它读取匹配的技能。项目与用户目录同名时先核对生效版本。

客户端的技能入口、子代理与外部服务是不同能力。缺少工具不自动授权安装、
开启扩展或另起会话。只有实际获准的独立执行者才可提供独立复验。
