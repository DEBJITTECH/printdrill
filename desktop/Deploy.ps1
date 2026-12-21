param([Parameter(Mandatory=$true)][ValidatePattern('^printdrill:[a-zA-Z0-9_.-]+$')][string]$Image)
$ErrorActionPreference = 'Stop'
function Invoke-PrintCluster {
    & kubectl --context docker-desktop --namespace printdrill @args
    if ($LASTEXITCODE -ne 0) { throw "Kubernetes command failed: $args" }
}
$yaml = kubectl kustomize k8s
if ($LASTEXITCODE -ne 0) {throw 'Unable to render k8s'}
if (@($yaml | Select-String 'image: printdrill:lab$').Count -ne 2) {throw 'Expected two application images'}
$previous = @{}
foreach ($name in 'api','worker') {
    $previous[$name] = Invoke-PrintCluster get deployment $name --ignore-not-found -o 'jsonpath={.spec.template.spec.containers[0].image}'
}
try {
    ($yaml -replace 'image: printdrill:lab$',"image: $Image") | kubectl --context docker-desktop -n printdrill apply -f -
    if ($LASTEXITCODE -ne 0) { throw 'Apply failed' }
    foreach ($name in 'api','worker') {
        Invoke-PrintCluster rollout status "deployment/$name" --timeout=150s
    }
    Get-Content "$PSScriptRoot/check.py" -Raw | kubectl --context docker-desktop -n printdrill exec -i deployment/api -- python -
    if ($LASTEXITCODE -ne 0) {throw 'Ticket smoke test failed'}
    Invoke-PrintCluster get pods
} catch {
    foreach ($name in 'api','worker') {
        if ($previous[$name] -and $previous[$name] -ne $Image) {
            kubectl --context docker-desktop -n printdrill set image "deployment/$name" "$name=$($previous[$name])"
            kubectl --context docker-desktop -n printdrill rollout status "deployment/$name" --timeout=90s
        }
    }
    throw
}
