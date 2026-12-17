# DeskBox · Connect an AI assistant

[中文](README.md) · **English**

DeskBox for Windows includes a local stdio MCP server. This repository provides an optional [Skill](skills/deskbox-widget/SKILL.md), a local discovery script and offline references.

## Send your assistant one sentence

> Connect this PC's DeskBox using https://github.com/Tianyu199509/deskbox-agent, reuse any existing connection, verify available features from this client and tell me the result, asking before installing software or replacing an existing configuration.

The assistant needs local access and a client that supports stdio registration. Some clients require a reload or a manual confirmation. Remote-only clients need a supported local bridge.

## What you can ask for

Try “Make a desktop widget and show me the preview before adding it.” Where supported, try “Save this meeting summary as a note and preview a list of follow-up tasks.”

[DeskBox 1.6.3](https://github.com/Tianyu199509/DeskBox/releases/tag/v1.6.3) exposes 27 MCP tools. It retains all 8 widget tools from 1.6.2 and adds 18 tools for tasks, notes and attachments plus one widget interaction test tool. Refresh discovery after upgrading an existing connection.

On older builds, use only the tools and arguments the connected client lists. Missing features do not trigger installation or replacement. See the [tool comparison](skills/deskbox-widget/references/TOOLS.md).

## Setup for assistants

1. Check the existing DeskBox connection first. Reuse a working tool listing.
2. If needed, obtain the repository, keep the entire skill directory together and run this command from the repository root on Windows. Installing the Skill is optional.

```powershell
powershell.exe -NoProfile -File ".\skills\deskbox-widget\scripts\ensure-deskbox.ps1"
```

3. Follow `status` and `nextAction`. For a trusted portable build, pass its absolute path with `-DeskBoxPath`. Register `deskbox` via the client's local stdio support using `mcpCommand` and `mcpArgs`. Keep existing permissions and unrelated entries intact.
4. Verify the actual client's tool listing. Report registration, desktop availability and the requested capability separately. For troubleshooting, see the [Skill](skills/deskbox-widget/SKILL.md).

The default probe only checks local installation information, the MCP catalog and desktop host status. It does not install software, write client settings, inspect widget content or query personal records.

[Complete examples](examples/widgets/README.md) · [Setup](docs/setup.md) · [Troubleshooting](docs/troubleshooting.md) · [Removal](docs/remove.md) · [Local reference sync](docs/sync.md) · [DeskBox](https://github.com/Tianyu199509/DeskBox)
