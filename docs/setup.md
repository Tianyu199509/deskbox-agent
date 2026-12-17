# 接入本机 DeskBox

## 已经有 DeskBox

先在 AI 客户端查找名为 `deskbox` 的服务。如果已经能发现工具，直接复用。也可以从 DeskBox 设置中的 AI 服务接入区域复制本机启动命令。

需要定位程序时，在仓库根目录运行以下命令。支持 Windows PowerShell 5.1 和 PowerShell 7。

```powershell
$probe = ".\skills\deskbox-widget\scripts\ensure-deskbox.ps1"
$setup = & $probe | ConvertFrom-Json
$setup | Select-Object status, version, toolCount, hostVersion, hostToolCount
```

- 已注册的独立安装版使用本机绝对路径。商店版使用当前用户的应用执行别名。
- 便携版或多份安装请显式指定可信路径，例如 `& $probe -DeskBoxPath 'D:\Apps\DeskBox\DeskBox.exe'`。脚本不会自动执行一个仅凭进程名找到的程序。
- 若桌面尚未运行且你希望打开它，使用 `& $probe -StartHost`。指定过路径的请保留相同路径参数。
- 若设置页或客户端没有命令行接入能力，可手动添加本地 MCP 服务。参数如下。

| 配置项 | 使用的值 |
| --- | --- |
| 服务名 | `deskbox` |
| 传输 | `stdio` |
| 程序 | `$setup.mcpCommand` |
| 参数数组 | `$setup.mcpArgs`，其中只有 `--mcp` |

需要 JSON 时用 `$setup.config | ConvertTo-Json -Depth 8` 获取带真实本机路径的通用示例。只合并需要的条目，客户端格式以其支持的配置方式为准。不要把带空格的路径拆成几个参数，也不要把 `--mcp` 拼进程序路径。连接本机 MCP 不需要 API 密钥。

## 还没安装

可以从 [Microsoft Store](https://apps.microsoft.com/detail/9PBZSNB4D69H) 或 [DeskBox Releases](https://github.com/Tianyu199509/DeskBox/releases/latest) 安装。助手代装需要获得用户同意。确认后可在仓库根目录运行以下命令。

```powershell
powershell.exe -NoProfile -File ".\skills\deskbox-widget\scripts\ensure-deskbox.ps1" -Install -StartHost
```

安装选项只用于未找到已有安装时。脚本按系统架构选择正式发布的 x64 或 ARM64 安装包，检查来源和 SHA-256。1.6.3 起还必须通过 Windows 数字签名及发布者 Tianyu Zhu 校验。校验失败时停止。已有商店版请通过商店更新，避免重复安装。已有独立版请通过原渠道升级。

## 版本与授权

- 1.6.3 新增的待办、随记、附件和交互测试工具以实际连接返回的清单为准。外部客户端可能会把返回的数据交给它使用的模型服务，授权之前请检查范围。
- 同一连接内，可选的待办临时授权只适用于同一清单、同一类操作，最长 15 分钟。断开连接即可撤销。访问附件时单独确认。
- 1.6.2 保留 8 个格子工具。1.6.0 等更早版本按实际发现的工具和参数调用。没有 MCP 的版本请通过原渠道更新。无需为了检测而安装第二份程序。
- 商店版请启用 Windows 应用执行别名。商店版不支持自定义组件运行本地命令。

## 验证接入

1. 本机探测成功时 `mcpSupported` 为真，`tools` 列出这份程序提供的工具。宿主在线时还会比较版本和工具数量。二者一致只是初步检查。
2. 用实际客户端重新连接，检查它列出的工具及输入参数。支持直接调用协议的客户端完成 `initialize` 和 `notifications/initialized` 后，调用 `tools/list`，遇到 `nextCursor` 继续请求下一页。
3. 只有本机脚本成功、客户端没有工具时，报告“本机服务可用，客户端尚未确认连接”。请勿通过创建、列出用户记录或截屏来验证接入。
4. 任务开始前检查对应工具。新增工具、升级、重连或出现工具不存在错误时重新发现。权限被拒绝时停止相关操作。

[状态排查](troubleshooting.md) · [可选 Skill](../skills/deskbox-widget/SKILL.md)
