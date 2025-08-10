[CmdletBinding()]
param(
    [string]$WebhookUrl = "EnterN8NWebHookUrlHere",
    [int]$DaysBack = 7,
    [bool]$IncludeUnlock = $true,
    [string]$Language = 'none',
    [string]$LocalCsvPath = ""
)

function Get-LogonTypeName([int]$lt) {
    switch ($lt) {
        2  { 'Interactive' }
        7  { 'Unlock' }
        10 { 'RemoteInteractive' }
        11 { 'CachedInteractive' }
        default { "Type_$lt" }
    }
}

function Should-FilterUser($user, $domain) {
    if (-not $user) { return $true }
    if ($user -match '\$$') { return $true }
    if ($domain -in @('NT AUTHORITY','Window Manager','NT SERVICE','NT VIRTUAL MACHINE')) { return $true }
    if ($user -in @('SYSTEM','LOCAL SERVICE','NETWORK SERVICE','ANONYMOUS LOGON')) { return $true }
    if ($user -match '^(UMFD|DWM)-\d+$') { return $true }
    if ($user -match '^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$') { return $true }
    return $false
}

function Get-HumanLogons([datetime]$since, [bool]$includeUnlock) {
    $filter = @{ LogName='Security'; Id=4624; StartTime=$since }
    $raw = Get-WinEvent -FilterHashtable $filter -ErrorAction Stop
    $wanted = @(2,10,11)
    if ($includeUnlock) { $wanted += 7 }

    $out = foreach ($e in $raw) {
        $xml = [xml]$e.ToXml()
        $kv  = @{}
        foreach ($d in $xml.Event.EventData.Data) { $kv[$d.Name] = $d.'#text' }

        $tUser   = $kv['TargetUserName']
        $tDomain = $kv['TargetDomainName']
        $wks     = $kv['WorkstationName']
        $ip      = $kv['IpAddress']
        $ltTxt   = $kv['LogonType']
        if (-not $ltTxt) { continue }
        $lt      = [int]$ltTxt
        if ($wanted -notcontains $lt) { continue }
        if (Should-FilterUser $tUser $tDomain) { continue }
        $comp = if ([string]::IsNullOrWhiteSpace($wks) -or $wks -eq '-') { $env:COMPUTERNAME } else { $wks }

        [PSCustomObject]@{
            Timestamp     = $e.TimeCreated.ToString('o')
            Date          = $e.TimeCreated.ToString('dd.MM.yyyy')
            Time          = $e.TimeCreated.ToString('HH:mm')
            User          = $tUser
            Domain        = $tDomain
            Computer      = $comp
            IpAddress     = if ($ip) { $ip } else { '' }
            LogonType     = $lt
            LogonTypeName = (Get-LogonTypeName $lt)
            LogonId       = $kv['TargetLogonId']
        }
    }

    $out = $out | Sort-Object { [datetime]$_.Timestamp }

    $dedup = @()
    $seen  = @{}
    foreach ($r in $out) {
        $id = if ([string]::IsNullOrEmpty($r.LogonId)) { '' } else { $r.LogonId }
        $key = '{0}|{1}|{2}' -f $r.User, $r.LogonType, $id
        if (-not $seen.ContainsKey($key)) {
            $seen[$key] = [datetime]$r.Timestamp
            $dedup += $r
            continue
        }
        $delta = ([datetime]$r.Timestamp) - ([datetime]$seen[$key])
        if ($delta.TotalMinutes -gt 2) {
            $seen[$key] = [datetime]$r.Timestamp
            $dedup += $r
        }
    }

    return $dedup
}

function Render-Line($r) {
    $ip = $r.IpAddress
    $ipPart = if ($ip -and $ip -ne '127.0.0.1' -and $ip -ne '::1') { " - IP $ip" } else { "" }
    $howEn = switch ($r.LogonType) { 2 { 'interactive' } 7 { 'unlock' } 10 { 'remote - RDP' } 11 { 'interactive - cached' } default { $r.LogonTypeName } }
    "On $($r.Date) at $($r.Time), user $($r.User) logged on to $($r.Computer) $howEn (Logon Type $($r.LogonType))$ipPart"
}

function Build-Stats([object[]]$events) {
    $byUser = @{}
    $byType = @{}
    foreach ($r in $events) {
        $u = if ($r.User) { $r.User } else { '<unknown>' }
        $t = if ($r.LogonTypeName) { $r.LogonTypeName } else { "Type_$($r.LogonType)" }
        $byUser[$u] = ([int]$byUser[$u]) + 1
        $byType[$t] = ([int]$byType[$t]) + 1
    }
    [PSCustomObject]@{ byUser = $byUser; byType = $byType }
}

function Build-Payload([object[]]$events, [string]$compName, [string]$lang) {
    $payload = [ordered]@{
        generatedAt = (Get-Date).ToString('o')
        computerName = $compName
        total       = ($events | Measure-Object).Count
        items       = $events
        stats       = (Build-Stats -events $events)
    }
    if ($lang -ne 'none') {
        $lines = foreach ($e in $events) { Render-Line -r $e }
        $payload['lines'] = $lines
    }
    return $payload
}

try {
    $since = (Get-Date).AddDays(-1 * [math]::Abs($DaysBack))
    $events = Get-HumanLogons -since $since -includeUnlock:$IncludeUnlock

    if ($LocalCsvPath) {
        $dir = Split-Path $LocalCsvPath -Parent
        if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
        $events | Export-Csv -NoTypeInformation -Encoding UTF8 -Path $LocalCsvPath
    }

    $payload = Build-Payload -events $events -compName $env:COMPUTERNAME -lang $Language
    $json = $payload | ConvertTo-Json -Depth 7

    if ($WebhookUrl -and $WebhookUrl.Trim().Length -gt 0) {
        $utf8 = [System.Text.Encoding]::UTF8
        $bytes = $utf8.GetBytes($json)
        Invoke-RestMethod -Method POST -Uri $WebhookUrl -Body $bytes -ContentType 'application/json; charset=utf-8' -Headers @{ 'Accept-Charset'='utf-8' } | Out-Null
    } else {
        $json
    }
}
catch {
    Write-Error $_.Exception.Message
    throw
}
