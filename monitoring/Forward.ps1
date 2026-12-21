param([ValidateSet("prometheus","alertmanager","grafana")][string]$Name)
$ports=@{prometheus="9091:9090";alertmanager="9094:9093";grafana="3001:3000"}
$binding=$ports[$Name]
$port=[int]($binding.Split(':')[0])
while ($true) {
    kubectl --context docker-desktop -n monitoring port-forward --address 127.0.0.1 "svc/$Name" $binding
    if (Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue) {break}
    Start-Sleep 4
}
