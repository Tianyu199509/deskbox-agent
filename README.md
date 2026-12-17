# DeskBox · AI 接入指南

**中文** · [English](README.en.md)

把 Windows 上的 DeskBox 接到支持本地 MCP 的 AI 助手。DeskBox 自带服务，启动命令为 `DeskBox.exe --mcp`。这里提供接入说明、可选的 [Skill](skills/deskbox-widget/SKILL.md) 和本地检测脚本。

## 复制这句话给你的 AI 助手

> 请按 https://github.com/Tianyu199509/deskbox-agent 帮我接入本机 DeskBox，优先复用已有连接，完成后从当前客户端检查可用功能并告诉我结果，安装软件或替换已有配置前先问我。

如果助手能访问本机并管理 MCP，它可以完成检测、注册和验证。客户端要求确认、重载或手动配置时，按提示完成该步即可。仅支持远程连接的客户端需要自己的本地桥接能力。

## 接入后可以这样说

- “做个桌面小组件，把我关心的数据放在一起，先给我看预览。”
- “把这段会议记录存成随记，把需要跟进的事拆成待办，先让我看看清单。”
- “查一下上次讨论的方案，把今天的结论追加到那条随记里。”

[DeskBox 1.6.3](https://github.com/Tianyu199509/DeskBox/releases/tag/v1.6.3) 提供 27 个 MCP 工具，保留 1.6.2 的全部 8 个格子工具，新增 18 个待办、随记与附件相关工具及 1 个格子交互测试工具。已有连接升级后请重新发现工具，无需重建配置。

旧版本按客户端实际列出的工具工作。缺少某项能力时保留可用功能，不自动升级或替换安装。查看[工具对照表](skills/deskbox-widget/references/TOOLS.md)。

## 助手接入步骤

1. 先检查当前客户端已有的 DeskBox 连接。能列出工具即可复用，用户只要求接入时无需打开格子或读取个人数据。
2. 需要检测时，将本仓库下载到本机，保留完整的 [skills/deskbox-widget](skills/deskbox-widget) 目录。进入仓库根目录运行下方命令。安装 Skill 是可选项。
3. 根据返回的 `status` 处理安装、路径或宿主问题。用客户端支持的注册方式配置名为 `deskbox` 的本地 stdio 服务，分别传入 `mcpCommand` 与 `mcpArgs`。保留其他配置和信任设置。
4. 从该客户端重新发现工具。如需原生桌面操作，先检查宿主状态。分别报告客户端是否已连接、桌面是否可用、用户要的功能是否存在。

```powershell
powershell.exe -NoProfile -File ".\skills\deskbox-widget\scripts\ensure-deskbox.ps1"
```

默认检测只读取本机安装信息、MCP 工具目录和桌面宿主状态。它不会下载安装、修改客户端配置、打开格子、读取待办随记或发送个人数据。遇到多个版本时可用 `-DeskBoxPath` 选定可信程序。

[完整格子示例](examples/widgets/README.md) · [详细接入](docs/setup.md) · [常见问题](docs/troubleshooting.md) · [停用和移除](docs/remove.md) · [本地自动同步](docs/sync.md) · [DeskBox 主项目](https://github.com/Tianyu199509/DeskBox)
