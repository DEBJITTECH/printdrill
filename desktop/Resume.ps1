param([string]$Java)
$ErrorActionPreference='Stop'
docker info --format '{{.ServerVersion}}'
if ($LASTEXITCODE) {throw 'Start Docker Desktop first'}
& "$PSScriptRoot\Start-Controller.ps1"
$ready=$false
for ($attempt=0;$attempt -lt 60;$attempt++) {
    try {
        $result=Invoke-WebRequest -UseBasicParsing -Uri http://127.0.0.1:8090/login -TimeoutSec 3
        if ($result.StatusCode -eq 200) {$ready=$true;break}
    } catch {}
    Start-Sleep 3
}
if (!$ready){throw 'Check docker logs printdrill-jenkins'}
& "$PSScriptRoot\Start-Agent.ps1" -Java $Java
if (!(Get-NetTCPConnection -State Listen -LocalPort 8081 -ErrorAction SilentlyContinue)) {
    $proc=Start-Process powershell.exe -WindowStyle Hidden -ArgumentList "-NoProfile -NonInteractive -File `"$PSScriptRoot\Forward.ps1`"" -PassThru
    Write-Output "Forwarder PID $($proc.Id)"
}
Write-Output 'Desk http://127.0.0.1:8081/ | Jenkins http://127.0.0.1:8090/job/PrintDrill/'
