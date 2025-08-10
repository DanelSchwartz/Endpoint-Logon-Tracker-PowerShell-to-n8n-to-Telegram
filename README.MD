# Weekly Human Logon Report Automation

This project automates the collection and reporting of human user logons from Windows Event Logs. The data is processed and sent as a weekly summary to Telegram using **n8n**.

## Overview

* **PowerShell script** queries Windows Security Event Log for logon events.
* Filters out system and service accounts, keeping only human logons.
* Deduplicates events within a short timeframe.
* Sends results via **webhook** to an **n8n** workflow.
* **n8n** parses the data, formats it in HTML, and sends it to a Telegram chat.

## Components

### 1. PowerShell Script

* Queries Security log (`Event ID 4624`).
* Supports multiple logon types: Interactive, Unlock, Remote Interactive (RDP), Cached Interactive.
* Deduplication logic to avoid double-counting logons.
* Outputs data in JSON for webhook submission.

### 2. n8n Workflow

* **Webhook Trigger** receives JSON from PowerShell.
* **JavaScript Function** formats events grouped by day.
* **Telegram Node** sends weekly summary to a configured chat.

## Requirements

* Windows machine with PowerShell 5.1+
* Access to Security Event Log
* **n8n** instance (local or cloud)
* Telegram Bot Token & Chat ID

## Setup

1. **PowerShell Script**

   * Set the webhook URL in `$WebhookUrl` parameter.
   * Schedule with Windows Task Scheduler (weekly run).

2. **n8n Workflow**

   * Import the provided JSON workflow.
   * Replace placeholders (`<YOUR_TELEGRAM_BOT_TOKEN>`, `<YOUR_TELEGRAM_CHAT_ID>`).

3. **Telegram**

   * Create a bot via [@BotFather](https://t.me/BotFather).
   * Get the bot token and add it to the workflow.

## Example Output

**Human logons — DANEL-DESKTOP (total 24)**

```
04.08.2025
• 13:49 — user Danel logged on to DANEL-DESKTOP interactive (Logon Type 2)
• 15:54 — user Danel logged on to DANEL-DESKTOP interactive (Logon Type 2)
...
```

## License

MIT License
