# 格子结构与完整示例

这里的 `*.manifest.json` 是 1.6.2 版的结构片段，保留原有链接供查阅。带有 `$i18n` 的格子还需要语言文件，带脚本动作的格子还需要 `logic.js`。单独提交片段会导致校验失败。

如需可验证的完整示例，请在仓库根目录使用 PowerShell 7.2 或更新版本，从同一份可信的 DeskBox 安装中读取模板。命令只读取随程序安装的资源，支持本机实际存在的其他模板。

```powershell
$exe = 'D:\Apps\DeskBox\DeskBox.exe'
.\scripts\Get-DeskBoxExample.ps1 -DeskBoxPath $exe
$arguments = .\scripts\Get-DeskBoxExample.ps1 -DeskBoxPath $exe -Name 'agent-hud' | ConvertFrom-Json
```

将返回的对象作为 `deskbox_validate_manifest` 的参数，先确认当前客户端提供这个工具。这里只做校验，勿直接覆盖内置格子。需要创作时使用独立 ID，按用户需求自由设计。

商店执行别名旁没有模板目录时，优先通过当前 MCP 提供的模板或规范查询能力按需读取。亦可查阅 [1.6.2 版随附资源](https://github.com/Tianyu199509/DeskBox/tree/v1.6.2/src/DeskBox/Assets/CustomWidgets/Templates)。
