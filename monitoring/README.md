# Monitoring PrintDrill on Docker Desktop

For daily use of the complete installed lab, see the [single start and stop script](../OPERATIONS.md). The component-specific steps below cover setup and troubleshooting.

This is the standalone Kubernetes monitoring stack for one Docker Desktop Linux node. It runs in the monitoring namespace. The earlier Compose stack on 3000 and 9090 has its own data. No Helm release, cluster reset, public ingress or cloud account is needed.

## 1. Check the prerequisites

Open PowerShell in the repository root. Start Docker Desktop with Kubernetes and [deploy PrintDrill](../desktop/README.md) first. Use the Docker Desktop kubeadm cluster. These commands leave your default kubectl context unchanged.

```powershell
kubectl --context docker-desktop get nodes
kubectl --context docker-desktop get storageclass
kubectl --context docker-desktop -n printdrill get deployments,svc,pvc
kubectl --context docker-desktop get namespaces
```

Expect a Ready node, a default storage class, an available API, MongoDB and worker, and service/api on port 8080. On a new machine, confirm the monitoring namespace and the printdrill-metrics-reader ClusterRole and binding are available for this lab. Do not apply on top of another monitoring installation.

## 2. Install and inspect the stack

```powershell
.\monitoring\Install.ps1
kubectl --context docker-desktop -n monitoring get deployments,svc,pvc
```

[Install.ps1](Install.ps1) creates the namespace if missing, applies [Kustomize](kustomization.yaml), waits for five rollouts, then runs [Start.ps1](Start.ps1). Each configuration or dashboard gets a content-based ConfigMap name. Applying changes updates the workloads that consume the changed files. A single replica with Recreate strategy can briefly interrupt collection during upgrades.

| Component | Job |
|---|---|
| Node Exporter | Reads CPU, memory, time and load from the Docker Desktop Linux environment. This deployment assumes one node. |
| kube-state-metrics | Watches Kubernetes objects and reports desired versus available replicas, phases, restarts and node conditions. |
| Prometheus | Scrapes five endpoints every 10 seconds, stores samples and evaluates rules every 10 seconds. |
| Alertmanager | Groups alerts by name and namespace. The local receiver has no external notification integration. |
| Grafana | Queries Prometheus and loads two versioned dashboards with anonymous Viewer access. |

[Storage and resource settings](stack.yaml) allocate a 2 GiB claim for Prometheus and 256 MiB for Alertmanager. Prometheus retains data for up to three days, subject to a 1500 MB size limit. Grafana dashboards and its data source are provisioned from Git. Local Grafana state is ephemeral.

[RBAC](rbac.yaml) permits only list and watch for pods, nodes, Deployments and PVCs across the cluster. The other four pods do not mount service account tokens. Services are ClusterIP. Local forwarders bind 127.0.0.1. Keep these endpoints private. Other pods in the cluster may still reach the services. Anyone who can access Alertmanager may silence alerts.

## 3. Open the dashboards

| Local page | Read it this way |
|---|---|
| [Cluster health](http://127.0.0.1:3001/d/pd-cluster/printdrill-7c-cluster-health) | Check Ready nodes, Running pods, Bound claims and firing alerts, then inspect CPU, memory, pod counts and scrape latency. |
| [Queue recovery](http://127.0.0.1:3001/d/pd-queue/printdrill-7c-queue-recovery) | Compare waiting and completed jobs with available workers and alerts over the same interval. |
| [Prometheus targets](http://127.0.0.1:9091/targets) | Expect state, node, printdrill, prometheus and alertmanager to be UP. |
| [Prometheus rules](http://127.0.0.1:9091/alerts) | Distinguish pending alerts from firing alerts. |
| [Alertmanager](http://127.0.0.1:9094/#/alerts) | See active alerts and expand a group for labels and response guidance. |

Wait about one minute for rate calculations, then check the dashboards through the same Grafana data source used by the browser.

```powershell
.\monitoring\Verify.ps1
```

Expect five healthy targets, nine healthy rules and eight queries with data on each dashboard. A healthy rule can still be firing. Rule health means its evaluation succeeded. The number of active alerts should normally return to zero after a drill.

![Cluster dashboard with Docker Desktop CPU, memory, pods and scrape duration](../docs/images/k8s-cluster.png)

## 4. Understand the thresholds

Prometheus begins timing a condition when it is first observed. It must remain true for the hold time to fire. The scrape interval and evaluation schedule affect detection. The Alertmanager group wait is 10 seconds. A failed monitoring stack cannot report its own complete outage. Independent external monitoring would be needed for that.

| Alert | Condition and hold | First check |
|---|---|---|
| PrintWorkerStopped | Worker availability zero or missing for 30s | Desired replicas and rollout |
| PrintQueueStalled | More than five waiting, at least three completion samples and no change over 30s, held for 20s | Worker logs and MongoDB |
| PrintAPIDown | PrintDrill scrape fails or disappears for 30s | Service, endpoints and readiness |
| MonitoringTargetDown | A configured non-app scrape fails for 1m | Prometheus Targets page |
| NodeNotReady | Ready condition false or unknown for 1m | Node description and Docker Desktop |
| DeploymentShortfall | Desired exceeds available in monitoring or printdrill for 2m | Pending pods and events |
| FrequentRestarts | Estimated increase of at least three restarts per container over 10m, held for 30s | Previous logs and resource limits |
| NodeCPUHigh | Two-minute average CPU above 85% for 5m | Busy workloads and VM CPU allocation |
| NodeMemoryHigh | Memory usage above 90% for 5m | VM capacity and workload memory limits |

These are starter thresholds for this lab. Adjust [rules.yml](rules.yml) for your baseline. The queue alert can fire quickly if the preceding 30 seconds were already idle. A small stalled queue of five or fewer is outside that rule. The app reports cumulative completed documents as a gauge. No separate physical printer or MongoDB query profiler is monitored.

## 5. Run a controlled incident

Use only a disposable local queue. Start with one worker and zero jobs waiting. Avoid running the drill during a Jenkins deployment. Open Grafana and Alertmanager side by side. This block restores the worker even when a request fails.

```powershell
$desk = 'http://127.0.0.1:8081'
Invoke-RestMethod "$desk/stats"
try {
    kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=0
    if ($LASTEXITCODE) { throw 'Scale failed' }
    kubectl --context docker-desktop -n printdrill wait --for=delete pod -l app=worker --timeout=90s
    if ($LASTEXITCODE) { throw 'Worker has not stopped' }
    1..20 | ForEach-Object {
        Invoke-RestMethod "$desk/jobs" -Method Post -ContentType application/json -Body '{"pages":2}' -ErrorAction Stop
    }
    Invoke-RestMethod "$desk/stats"
    Start-Sleep 90
    (Invoke-RestMethod http://127.0.0.1:9094/api/v2/alerts).labels.alertname
} finally {
    kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=1
}
```

After about a minute, check the [desk](http://127.0.0.1:8081/stats) and Alertmanager. The waiting count should fall to zero, completed jobs should rise by 20 and both alerts should resolve. Alertmanager shows current alerts, while Grafana's historical graph preserves the incident during retention.

![Two firing alerts grouped in the local Alertmanager](../docs/images/k8s-alerts.png)

![Twenty jobs accumulate, then drain as the worker returns](../docs/images/k8s-queue.png)

**Recorded drill.** The Kubernetes database started with three completed tickets. The API accepted twenty unique submissions while the worker was absent. Both alerts arrived in Alertmanager. At the final check there were 23 completed tickets, zero waiting, one worker and no active alerts. The screenshots show this trial, so later Jenkins smoke tests may increase the total.

## 6. Validate edits and recover access

```powershell
kubectl --context docker-desktop -n monitoring exec deploy/prometheus -- promtool check config /etc/prometheus/prometheus.yml
kubectl --context docker-desktop -n monitoring exec deploy/alertmanager -- amtool check-config /etc/alertmanager/alertmanager.yml
$m = (Resolve-Path monitoring).Path
docker run --rm --network none --mount "type=bind,source=$m,target=/checks,readonly" -w /checks --entrypoint /bin/promtool prom/prometheus:v3.5.1 test rules rules.test.yml
```

Edit the [cluster](dashboards/cluster.json) or [queue](dashboards/queue.json) JSON and rerun Install.ps1. Check dashboard changes in Git. The desktop Jenkins pipeline deploys the application only. Apply monitoring changes separately from the reviewed local checkout.

After signing back into Windows run `.\monitoring\Start.ps1` once Docker Desktop is ready. If a port is busy the launcher skips it. Verify the listener and rerun Verify.ps1 before assuming it belongs to this lab. For manual foreground access use `kubectl --context docker-desktop -n monitoring port-forward --address 127.0.0.1 svc/grafana 3001:3000`. The other mappings are Prometheus 9091 to 9090 and Alertmanager 9094 to 9093.

For missing panels, inspect Targets and the time range, compare the Windows and Docker VM clocks, and check pods with `kubectl --context docker-desktop -n monitoring get pods`. For failed starts, describe the affected pod and check image pulls, memory and PVC binding. The legacy [operator example](../lab/monitor.yaml) requires Prometheus Operator CRDs and is not used here.

To pause the stack, scale its five Deployments to zero in the dedicated monitoring namespace. Rerun Install.ps1 to restore them. To retire it, end the local forwarding session, preserve any data you need, and review the resources before removing them. Deleting the PVCs or namespace can erase history. The cluster-scoped printdrill-metrics-reader binding and role require separate cleanup if you remove only the namespace.
