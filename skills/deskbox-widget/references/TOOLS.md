# DeskBox MCP tools

Generated from DeskBox 1.6.3 by scripts/Sync-DeskBoxAgent.ps1. This local snapshot contains 27 tools.
Check the connected server with tools/list. A local build may be newer than the installed release.
Use [tools.json](tools.json) for full schemas and annotations and [the baseline](baseline-1.6.2.json) for 1.6.2.

| Tool | In 1.6.2 | Read-only hint | Purpose |
| --- | --- | --- | --- |
| deskbox_capture_widget_preview | Yes | Yes | Capture a real native WinUI 3 PNG screenshot of a live DeskBox Custom Widget or a pending staged bundle so you can visually inspect layout, typography, spacing, Light/Dark theme contrast, and measured overflow. |
| deskbox_get_capability_spec | Yes | Yes | Query DeskBox's Single-Source-of-Truth Capability Registry (37 atomic capsules across weather, calendar/lunar, systemMetrics, deviceState/system.control, file.transform/DropZone, secret vault + authenticated httpJson headers, aiMonitor,... |
| deskbox_get_studio_context | Yes | Yes | Read live Widget Workshop (Studio) context when collaborating with the user: whether Workshop is open, active widgetId/name, user-selected target node path, capsule vs expanded viewport focus, pinned capabilities, workPlan (verifiedSteps... |
| deskbox_get_widget_spec | Yes | Yes | Get DeskBox's native WinUI 3 Custom Widget developer specification (SKILL.md), Tier-0 capability directory, and optional JSON Schema. |
| deskbox_list_widgets | Yes | Yes | List all Custom Widgets in DeskBox (widgetId, name, icon, workspace directory, manifest.json path), or pass 'widgetId' to inspect one widget's full manifest.json and live runtime state (including sourceStatus/sourceError, displayMode, co... |
| deskbox_note_create | No | No | Create a note with body, title, HTTP(S) url or imageBase64. |
| deskbox_note_get | No | Yes | Read one note, including its text, tags and attachment metadata. |
| deskbox_note_merge | No | No | Combine active notes in ids order into one new note. |
| deskbox_note_open | No | No | Show an existing note in its native desktop window. |
| deskbox_note_remove | No | No | Soft delete one note, with temporary in-memory undo. |
| deskbox_note_restore | No | No | Restore a retained MCP note deletion during the undo window in this process. |
| deskbox_note_search | No | Yes | Search notes by title, body, URL or tag. |
| deskbox_note_split | No | No | Create new text notes at literal separator boundaries. |
| deskbox_note_update | No | No | Patch a note. |
| deskbox_push_widget_data | Yes | No | Push live reactive state key-values or collection records to a DeskBox Custom Widget (e.g. |
| deskbox_test_widget | No | Yes | Test an uncommitted stageId. |
| deskbox_todo_add | No | No | Create task. |
| deskbox_todo_get | No | Yes | Get one task with steps, notes, links and attachment metadata. |
| deskbox_todo_list | No | Yes | List enabled lists or task summaries. |
| deskbox_todo_note_attachment | No | Yes | Read one managed attachment after separate approval. |
| deskbox_todo_note_batch | No | No | Preview or apply 1–32 mutations after one approval. |
| deskbox_todo_note_link | No | No | Link or unlink existing records. |
| deskbox_todo_remove | No | No | Soft delete one task. |
| deskbox_todo_restore | No | No | Restore a retained MCP deletion during the undo window in the same host process. |
| deskbox_todo_update | No | No | Patch task, set completion, schedule, steps, notes or attachments. |
| deskbox_upsert_widget | Yes | No | Validate and STAGE a DeskBox Custom Widget. |
| deskbox_validate_manifest | Yes | Yes | Validate a DeskBox Custom Widget manifest.json string, checking JSON syntax, supported WinUI components/actions, and undeclared state/settings/collections references. |
