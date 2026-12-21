$ErrorActionPreference='Stop'
function Invoke-MonitoringKubectl {
    & kubectl --context docker-desktop @args
    if ($LASTEXITCODE) {throw "kubectl failed: $args"}
}
$namespace=Invoke-MonitoringKubectl get namespace monitoring --ignore-not-found -o name
if (!$namespace) { Invoke-MonitoringKubectl create namespace monitoring }
Invoke-MonitoringKubectl apply -k $PSScriptRoot
foreach ($app in 'node-exporter','kube-state-metrics','alertmanager','prometheus','grafana') {
    Invoke-MonitoringKubectl -n monitoring rollout status "deployment/$app" --timeout=300s
}
& "$PSScriptRoot\Start.ps1"
