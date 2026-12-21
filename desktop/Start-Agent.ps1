param([string]$Java)
$ErrorActionPreference = 'Stop'
$env:DESK_TOOLS = $PSScriptRoot
$runtime = Join-Path $env:LOCALAPPDATA 'PrintDrillLab'
$homeDir = Join-Path $runtime 'agent'
New-Item -ItemType Directory -Force $homeDir | Out-Null
if (!$Java) {
    $candidate = Get-ChildItem "$PSScriptRoot\..\..\..\work\java\*\bin\java.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($candidate) { $Java=$candidate.FullName } else { $Java=(Get-Command java.exe).Source }
}
$pidFile = Join-Path $runtime 'agent.pid'
if (Test-Path $pidFile) {
    $old = Get-Process -Id ([int](Get-Content $pidFile)) -ErrorAction SilentlyContinue
    if ($old -and $old.ProcessName -eq 'java') {Write-Output 'Agent already running';return}
}
$identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
& icacls.exe $runtime /inheritance:r /grant:r "*${identity}:(OI)(CI)F" | Out-Null
if ($LASTEXITCODE) {throw 'Unable to restrict agent directory'}
$token=Join-Path $runtime 'agent.key'
$jar=Join-Path $runtime 'agent.jar'
$key = docker exec printdrill-jenkins cat /var/jenkins_home/desk-win.key
if ($LASTEXITCODE -or $key -notmatch '^[a-f0-9]{64}$') {throw 'Controller not ready. Check docker logs.'}
[IO.File]::WriteAllText($token,$key,[Text.Encoding]::ASCII)
$remoting = docker exec printdrill-jenkins sh -c 'ls /var/jenkins_home/war/WEB-INF/lib/remoting-*.jar'
if ($LASTEXITCODE -or !$remoting) {throw 'Missing controller remoting jar'}
docker cp "printdrill-jenkins:$remoting" $jar
if ($LASTEXITCODE) {throw 'Cannot copy agent jar'}
$arguments = "-Xmx256m -jar `"$jar`" -url http://127.0.0.1:8090/ -secret `"@$token`" -name desk-win -webSocket -workDir `"$homeDir`""
$proc = Start-Process -FilePath $Java -ArgumentList $arguments -WorkingDirectory $runtime -WindowStyle Hidden -PassThru -RedirectStandardOutput "$runtime\agent.out" -RedirectStandardError "$runtime\agent.err"
$proc.Id | Set-Content $pidFile
Write-Output "Agent PID $($proc.Id)"
