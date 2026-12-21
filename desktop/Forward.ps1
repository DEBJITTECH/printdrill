# Stay on loopback. kubectl follows a single pod, so reconnect after rollouts.
while ($true) {
    & kubectl --context docker-desktop -n printdrill port-forward --address 127.0.0.1 service/api 8081:8080
    if (Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 8081 -State Listen -ErrorAction SilentlyContinue) {break}
    Start-Sleep -Seconds 3
}
