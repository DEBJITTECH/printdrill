#Requires -Version 5.1
<#
.SYNOPSIS
Start, inspect or stop the installed PrintDrill lab on Windows.
.EXAMPLE
.\PrintDrill.ps1 start
.EXAMPLE
.\PrintDrill.ps1 stop -StopDockerDesktop
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true, Position=0)]
    [ValidateSet('start','stop','status')]
    [string]$Action,
    [switch]$StopDockerDesktop,
    [string]$Java
)
$ErrorActionPreference = 'Stop'
if ($StopDockerDesktop -and $Action -ne 'stop') {throw 'Use -StopDockerDesktop only with stop.'}
$runtime = Join-Path $env:LOCALAPPDATA 'PrintDrillLab'
$groups = [ordered]@{
    printdrill = @('mongo','api','worker')
    monitoring = @('node-exporter','kube-state-metrics','alertmanager','prometheus','grafana')
}
$urls = [ordered]@{
    'Compose API' = '8080/ready'
    'Compose Grafana' = '3000/api/health'
    'Compose Prometheus' = '9090/-/ready'
    'Kubernetes API workload' = '8081/ready'
    'Kubernetes Grafana' = '3001/api/health'
    'Kubernetes Prometheus' = '9091/-/ready'
    'Alertmanager' = '9094/-/ready'
    'Jenkins' = '8090/login'
}
function Invoke-LabDocker {
    & docker --context desktop-linux @args
    if ($LASTEXITCODE) {throw "Docker failed: $args"}
}
function Invoke-LabCluster {
    & kubectl --context docker-desktop --request-timeout=35s @args
    if ($LASTEXITCODE) {throw "Kubernetes failed: $args"}
}
function Test-LabEngine {
    $ErrorActionPreference = 'Continue'
    & docker --context desktop-linux info --format '{{.ServerVersion}}' 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}
function Test-LabCluster {
    $ErrorActionPreference = 'Continue'
    $ready = & kubectl --context docker-desktop --request-timeout=5s get --raw=/readyz 2>$null
    return ($LASTEXITCODE -eq 0 -and $ready -eq 'ok')
}
function Wait-LabCondition([string]$Label,[scriptblock]$Check,[int]$Seconds=180) {
    $until = (Get-Date).AddSeconds($Seconds)
    do {
        if (& $Check) {return}
        Start-Sleep -Seconds 3
    } while ((Get-Date) -lt $until)
    throw "Timed out waiting for $Label. Run .\PrintDrill.ps1 status and see OPERATIONS.md."
}
function Get-LabHelpers {
    $processes = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='java.exe' OR Name='kubectl.exe'"
    $paths = @('desktop\Forward.ps1','monitoring\Forward.ps1') | ForEach-Object {
        [regex]::Escape((Join-Path $PSScriptRoot $_))
    }
    $pattern = '(?i)-File\s+"(' + ($paths -join '|') + ')"(?:\s|$)'
    $parents = @($processes | Where-Object {$_.Name -eq 'powershell.exe' -and $_.CommandLine -match $pattern})
    $parents
    $processes | Where-Object {
        ($_.Name -eq 'kubectl.exe' -and $_.CommandLine -match '--context docker-desktop -n (monitoring|printdrill) port-forward --address 127\.0\.0\.1 ' -and
            ($_.ParentProcessId -in $parents.ProcessId -or $_.CommandLine -match '(service/api 8081:8080|svc/grafana 3001:3000|svc/prometheus 9091:9090|svc/alertmanager 9094:9093)$')) -or
        ($_.Name -eq 'java.exe' -and $_.CommandLine -like "*$runtime\agent.jar*" -and $_.CommandLine -match '-name desk-win\b' -and $_.CommandLine -match '127\.0\.0\.1:8090/')
    }
}
function Stop-LabHelpers {
    foreach ($p in @(Get-LabHelpers)) {
        $live=Get-CimInstance Win32_Process -Filter "ProcessId=$($p.ProcessId)"
        if ($live -and $live.CreationDate -eq $p.CreationDate -and $live.CommandLine -eq $p.CommandLine) {
            Write-Host "Stopping $($p.Name) PID $($p.ProcessId)"
            Stop-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
        }
    }
}
function Get-LabFailures {
    foreach ($entry in $urls.GetEnumerator()) {
        try {
            $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 4 -Uri ("http://127.0.0.1:" + $entry.Value)
            if ($r.StatusCode -ne 200) {$entry.Key}
        } catch {$entry.Key}
    }
}
function Get-LabDeployments([string]$Namespace) {
    $result = Invoke-LabCluster -n $Namespace get deployments -o json | ConvertFrom-Json
    $result.items | Where-Object {$_.metadata.name -in $groups[$Namespace]}
}
function Show-LabStatus {
    $engine = Test-LabEngine
    Write-Host "Docker Desktop engine available: $engine"
    if ($engine) {
        Invoke-LabDocker compose ps -a --format '{{.Name}}  {{.Status}}'
        Invoke-LabDocker ps -a --filter 'name=^/printdrill-jenkins$' --format '{{.Names}}  {{.Status}}'
        if (Test-LabCluster) {
            foreach ($ns in $groups.Keys) {
                foreach ($d in Get-LabDeployments $ns) {
                    Write-Host "$ns/$($d.metadata.name)  $([int]$d.status.readyReplicas)/$($d.spec.replicas) ready"
                }
            }
        } else {Write-Warning 'Docker Desktop Kubernetes unavailable.'}
        $missing = @(Get-LabFailures)
        if ($missing.Count) {Write-Host "Unreachable endpoints: $($missing -join ', ')"}
        else {Write-Host 'All eight HTTP endpoints responded.'}
    }
    Write-Host "Local PrintDrill helpers: $(@(Get-LabHelpers).Count)"
}
function Start-Lab {
    if (!(Test-LabEngine)) {
        Write-Host 'Starting Docker Desktop...'
        docker desktop start --timeout 180
        Wait-LabCondition 'Docker Desktop Linux engine' {Test-LabEngine}
    }
    Write-Host 'Waiting for docker-desktop Kubernetes...'
    Wait-LabCondition 'Kubernetes readiness' {Test-LabCluster} 300
    $installed = @()
    foreach ($ns in $groups.Keys) {
        $found = @(Get-LabDeployments $ns)
        if ($found.Count -ne $groups[$ns].Count) {throw "Incomplete $ns installation. See OPERATIONS.md for first-time setup."}
        $installed += $found
    }
    if (!(Invoke-LabDocker ps -a --filter 'name=^/printdrill-jenkins$' -q)) {throw 'Install the Jenkins controller first. See desktop/README.md.'}
    Write-Host 'Resuming Kubernetes workloads...'
    foreach ($d in $installed) {
        if ($d.spec.replicas -eq 0) {
            Invoke-LabCluster -n $d.metadata.namespace scale "deployment/$($d.metadata.name)" --replicas=1
        }
    }
    Write-Host 'Starting the Compose project...'
    Invoke-LabDocker compose up -d --no-recreate --wait --wait-timeout 180
    Wait-LabCondition 'all eight Kubernetes deployments' {
        foreach ($namespace in $groups.Keys) {
            $ready = @(Get-LabDeployments $namespace | Where-Object {
                $_.spec.replicas -gt 0 -and $_.status.availableReplicas -ge $_.spec.replicas
            })
            if ($ready.Count -ne $groups[$namespace].Count) {return $false}
        }
        return $true
    } 300
    Write-Host 'Resuming Jenkins, the Windows agent and loopback forwarding...'
    & "$PSScriptRoot\desktop\Resume.ps1" -Java $Java
    & "$PSScriptRoot\monitoring\Start.ps1"
    Wait-LabCondition 'all HTTP endpoints' { @(Get-LabFailures).Count -eq 0 }
    Wait-LabCondition 'Jenkins agent connection' {
        $log = Join-Path $runtime 'agent.err'
        $agents = @(Get-LabHelpers | Where-Object {$_.Name -eq 'java.exe'})
        return ($agents.Count -eq 1 -and (Test-Path $log) -and (Get-Content $log -Tail 50 | Select-String 'INFO: Connected'))
    } 90
    Write-Host 'PrintDrill running. Kubernetes http://127.0.0.1:8081/  Compose http://127.0.0.1:8080/'
    Write-Host 'Grafana http://127.0.0.1:3001/  Jenkins http://127.0.0.1:8090/'
}
function Stop-Lab {
    if (!(Test-LabEngine)) {
        Stop-LabHelpers
        if ($StopDockerDesktop) {
            $state = try {docker desktop status 2>$null} catch {''}
            if ($state -match '\brunning\b') {docker desktop stop --timeout 180}
        }
        Write-Host 'Desktop Linux engine unavailable. Local helper cleanup complete.'
        return
    }
    if (!(Test-LabCluster)) {throw 'Cannot reach docker-desktop. Check Docker Desktop Kubernetes and retry stop.'}
    $installed=@()
    foreach ($ns in $groups.Keys) {
        $hp = Invoke-LabCluster -n $ns get hpa -o json | ConvertFrom-Json
        foreach ($h in $hp.items) {
            if ($h.spec.scaleTargetRef.name -in $groups[$ns]) {
                throw "Autoscaler $($h.metadata.name) manages this lab. Review it before scaling to zero."
            }
        }
        $installed += @(Get-LabDeployments $ns)
    }
    if (Invoke-LabDocker ps --filter 'name=^/printdrill-jenkins$' -q) {
        Write-Host 'Waiting for any active PrintDrill build...'
        Wait-LabCondition 'Jenkins to finish its build' {
            $log = Invoke-LabDocker exec printdrill-jenkins sh -c 'cd /var/jenkins_home/jobs/PrintDrill/builds || exit 1; latest=$(ls -d [0-9]* 2>/dev/null | sort -n | tail -1); if test x$latest = x; then echo idle; else tail -n 3 $latest/log; fi'
            return [bool]($log -match '^idle$|Finished: ')
        } 1250
        Invoke-LabDocker stop -t 60 printdrill-jenkins
    }
    Write-Host 'Closing local forwarding and the build agent...'
    Stop-LabHelpers
    foreach ($ns in 'monitoring','printdrill') {
        $names = @($installed | Where-Object {$_.metadata.namespace -eq $ns -and $_.spec.replicas -gt 0 -and $_.metadata.name -ne 'mongo'} | ForEach-Object {"deployment/$($_.metadata.name)"})
        if ($names.Count) {Invoke-LabCluster -n $ns scale --replicas=0 @names}
    }
    Write-Host 'Stopping the Compose project and waiting for application pods...'
    Invoke-LabDocker compose stop -t 30
    Wait-LabCondition 'application pods to terminate' {
        $pods = Invoke-LabCluster -n printdrill get pods -l 'app in (api,worker)' -o name
        return !$pods
    }
    if ($installed | Where-Object {$_.metadata.name -eq 'mongo' -and $_.metadata.namespace -eq 'printdrill' -and $_.spec.replicas -gt 0}) {
        Invoke-LabCluster -n printdrill scale deployment/mongo --replicas=0
    }
    Wait-LabCondition 'PrintDrill and monitoring pods to stop' {
        foreach ($ns in $groups.Keys) {
            $selector = 'app in (' + ($groups[$ns] -join ',') + ')'
            if (Invoke-LabCluster -n $ns get pods -l $selector -o name) {return $false}
        }
        return $true
    }
    if ((Invoke-LabDocker compose ps --status running -q) -or (Invoke-LabDocker ps --filter 'name=^/printdrill-jenkins$' -q) -or @(Get-LabHelpers).Count) {
        throw 'A component is still running. Inspect status and retry stop.'
    }
    Write-Host 'PrintDrill is stopped. Containers, images and persistent volumes retained.'
    if ($StopDockerDesktop) {
        Write-Host 'Stopping Docker Desktop, including the Kubernetes control plane...'
        docker desktop stop --timeout 180
        if ($LASTEXITCODE) {throw 'Docker Desktop did not confirm shutdown.'}
        Wait-LabCondition 'Docker engine shutdown' {!(Test-LabEngine)} 60
    }
}

$originalContext = $env:DOCKER_CONTEXT
$originalProject = $env:COMPOSE_PROJECT_NAME
$originalFile = $env:COMPOSE_FILE
$lock = New-Object System.Threading.Mutex($false,'Local\PrintDrillLifecycle')
$owned = $false
Push-Location $PSScriptRoot
try {
    try {$owned = $lock.WaitOne(0)} catch [System.Threading.AbandonedMutexException] {$owned=$true}
    if (!$owned) {throw 'A PrintDrill command is already running. Wait for it to finish.'}
    $env:DOCKER_CONTEXT='desktop-linux'
    $env:COMPOSE_PROJECT_NAME='printdrillcheck'
    $env:COMPOSE_FILE=Join-Path $PSScriptRoot 'compose.yaml'
    switch ($Action) {
        start {Start-Lab}
        stop {Stop-Lab}
        status {Show-LabStatus}
    }
} finally {
    $env:DOCKER_CONTEXT=$originalContext
    $env:COMPOSE_PROJECT_NAME=$originalProject
    $env:COMPOSE_FILE=$originalFile
    Pop-Location
    if ($owned) {$lock.ReleaseMutex()}
    $lock.Dispose()
}
