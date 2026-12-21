$ErrorActionPreference = 'Stop'
$ports=@{prometheus=9091;alertmanager=9094;grafana=3001}
foreach ($name in $ports.Keys) {
    $port=$ports[$name]
    if (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue) {
        Write-Output "Port $port already in use, skipping $name"
        continue
    }
    $p=Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -NonInteractive -File `"$PSScriptRoot\Forward.ps1`" -Name $name"
    Write-Output "$name http://127.0.0.1:$port  Forwarder PID $($p.Id)"
}
