# Daily start and stop on Windows

Use [PrintDrill.ps1](PrintDrill.ps1) from the same checkout that owns your local Jenkins installation. It is the single command for the complete lab. Keep the desktop and monitoring folders beside it. This is a local Windows session tool, with no scheduled task or startup registration.

## 1. Prepare the lab once

For the existing installation, go straight to step 2. For a new checkout, use Docker Desktop in Linux container mode with the kubeadm cluster enabled, Docker Compose v2 or later, kubectl, Git, Windows PowerShell 5.1 and Java 21. Follow the [desktop setup](desktop/README.md#4-reproduce-the-installation-on-a-fresh-windows-machine) and [monitoring installation](monitoring/README.md#2-install-and-inspect-the-stack) first. The controller, its plugins, the database Secret, storage and all eight Deployments must already exist. Compose containers can be created on first start.

Use a trusted repository. The Jenkins Windows agent runs with your account's Docker and cluster permissions. The controller polls main for changes. The single-node lab assumes no autoscaler or external reconciler is changing the managed replica counts.

## 2. Open the project

In File Explorer open the folder containing PrintDrill.ps1, right-click an empty area and choose **Open in Terminal**. Use PowerShell. Verify the location.

```powershell
Test-Path .\PrintDrill.ps1
.\PrintDrill.ps1 status
```

The first command should print True. Status checks the local Docker engine, containers, Kubernetes readiness, local endpoints and helper processes. It does not start Docker. For a stopped lab the engine may be off or the Deployments may show 0/0.

## 3. Start everything

```powershell
.\PrintDrill.ps1 start
```

1. Start Docker Desktop if the Linux engine is off. Wait for the built-in Kubernetes API. The Minikube context is left unchanged.
2. Resume the PrintDrill and monitoring Deployments. A stopped Deployment returns to one replica. A running Deployment keeps its positive replica count. A temporary scale experiment is not saved across a stop.
3. Start MongoDB, API, worker, Grafana and Prometheus in the printdrillcheck Compose project. Existing containers are reused.
4. Start the controller and Windows Jenkins agent. Create the Kubernetes and monitoring port forwards on loopback.
5. Wait for the eight HTTP endpoints and Jenkins agent connection. Leave the terminal open until the script returns. It is then safe to close it.

If Java is at a custom location, use `.\PrintDrill.ps1 start -Java 'C:\path\to\bin\java.exe'`. The original test workspace also has a portable runtime. A cold start can take several minutes. Starting again is intended to restore missing components, not rebuild images or publish a release.

## 4. Confirm the lab is ready

```powershell
.\PrintDrill.ps1 status
.\monitoring\Verify.ps1
```

Allow a minute for Prometheus to gather samples before running the optional deeper check. If a Jenkins deployment replaces the API pod, the local forwarder may take a few seconds to reconnect.

| Service | Kubernetes lab | Compose lab |
|---|---|---|
| Print desk | [8081](http://127.0.0.1:8081/) | [8080](http://127.0.0.1:8080/) |
| Grafana | [3001](http://127.0.0.1:3001/) | [3000](http://127.0.0.1:3000/) |
| Prometheus | [9091](http://127.0.0.1:9091/targets) | [9090](http://127.0.0.1:9090/targets) |
| Alertmanager | [9094](http://127.0.0.1:9094/) | Alerts in Prometheus |
| Jenkins | [8090](http://127.0.0.1:8090/job/PrintDrill/) | Separate controller |

## 5. Choose a shutdown mode

Finish submissions first. If you want every job to complete before shutdown, check both desks for zero waiting jobs. The script preserves queued MongoDB records and does not wait for the queues to drain.

**Stop only PrintDrill** when you still need Docker Desktop for other projects.

```powershell
.\PrintDrill.ps1 stop
```

**Stop PrintDrill and quit Docker Desktop** when you are done with all Docker work. This optional switch affects every project using the Desktop engine. Check for unrelated work before using it.

```powershell
.\PrintDrill.ps1 stop -StopDockerDesktop
```

The shutdown sequence waits for the latest active PrintDrill Jenkins build, stops its controller and local agent, closes the lab's forwarding sessions, scales the named workloads to zero and stops the Compose project. It waits for the Kubernetes application pods to exit before scaling down MongoDB. Docker and Kubernetes may terminate pods or containers that exceed their grace period. Volumes, Jenkins history, images, cluster configuration and Git files remain available. No namespace reset, pruning or volume removal is performed.

## 6. Troubleshoot

- **Engine already off** — status and stop work without starting it. If Docker was closed separately, Kubernetes may restore its previous replica counts the next time Docker starts.
- **Cluster unavailable** — check `docker desktop kubernetes status` and `kubectl --context docker-desktop get nodes`. Wait for readiness. Do not reset a cluster to start the lab.
- **Another command is running** — wait for it to finish. A lock prevents overlapping operations within the same Windows session.
- **Partial start** — check the reported component, then rerun start. Use stop to unwind the lab if you no longer need it.
- **Busy port** — inspect the owner with `Get-NetTCPConnection -LocalPort 8081 -State Listen`, substituting the affected port. Close only the known conflicting application.
- **Jenkins agent unavailable** — check the [controller](http://127.0.0.1:8090/), Java 21 and `$env:LOCALAPPDATA\PrintDrillLab\agent.err`. Keep the local agent key private.
- **PowerShell blocks scripts** — review the downloaded files and follow your machine's execution policy. Avoid changing system-wide policy for this lab.
