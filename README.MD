# Human Logon Weekly Report (PowerShell → n8n → Telegram)

Collects Windows Security logon events for **human** sessions, deduplicates noisy duplicates, groups by day, and sends a weekly summary to Telegram.

## How it works
- **PowerShell** reads Event ID **4624** (Types **2, 7, 10, 11**), filters out services/virtuals, deduplicates, and posts JSON to an **n8n Webhook** (or prints JSON if no URL is set).
- **n8n** formats the JSON into a clean, bolded **HTML** message and sends it to **Telegram**.

## Requirements
- Windows with PowerShell 5+.
- n8n server.
- Telegram bot token + your chat ID.

## Setup

### 1) PowerShell
Save the script as `Collect-HumanLogons.ps1`.

Parameters:
- `-WebhookUrl` (string, default: empty) – n8n production webhook URL. If empty, script prints JSON to stdout.
- `-DaysBack` (int, default: 7) – lookback range.
- `-IncludeUnlock` (bool, default: true) – include logon type 7 (unlock).
- `-LocalCsvPath` (string, default: empty) – optional CSV export path.

Run manually:
```powershell
.\Collect-HumanLogons.ps1 -WebhookUrl "https://<your-n8n>/webhook/<path>" -DaysBack 7 -IncludeUnlock:$true
