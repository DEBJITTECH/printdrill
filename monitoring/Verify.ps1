$ErrorActionPreference='Stop'
function Read-MonitoringEndpoint([string]$URL) {
    for ($n=1;$n -le 6;$n++) {
        try {return Invoke-RestMethod $URL -TimeoutSec 8}
        catch { if ($n -eq 6) {throw}; Start-Sleep 3 }
    }
}
$prom='http://127.0.0.1:9091/api/v1'
$graf='http://127.0.0.1:3001/api'
$targets=(Read-MonitoringEndpoint "$prom/targets").data.activeTargets
$targets | Format-Table scrapePool,health,lastError
foreach ($job in 'node','state','alertmanager','prometheus','printdrill') {
    if (!($targets | Where-Object { $_.scrapePool -eq $job -and $_.health -eq 'up' })) {throw "Missing healthy target: $job"}
}
$rules=(Read-MonitoringEndpoint "$prom/rules").data.groups.rules
if ($rules.Count -lt 9 -or ($rules | Where-Object {$_.health -ne 'ok'})) {throw 'Review Prometheus rule health'}
Write-Output "$($rules.Count) healthy rules"
foreach ($uid in 'pd-cluster','pd-queue') {
    $dashboard=(Read-MonitoringEndpoint "$graf/dashboards/uid/$uid").dashboard
    if ($dashboard.panels.Count -lt 8) { throw "Incomplete dashboard: $uid" }
    foreach ($panel in $dashboard.panels) {
        $query=[uri]::EscapeDataString($panel.targets[0].expr)
        $rows=(Read-MonitoringEndpoint "$graf/datasources/proxy/uid/pd-prom/api/v1/query?query=$query").data.result
        if (!$rows) {throw "Missing metrics: $($panel.title)"}
    }
    Write-Output "$($dashboard.title) - $($dashboard.panels.Count) queries returned data"
}
$alerts=Read-MonitoringEndpoint 'http://127.0.0.1:9094/api/v2/alerts'
Write-Output "Alertmanager active alerts: $(@($alerts | Where-Object {$_}).Count)"
$alerts | ForEach-Object { $_.labels.alertname }
