# PrintDrill

[![CI](https://github.com/DEBJITTECH/printdrill/actions/workflows/ci.yml/badge.svg)](https://github.com/DEBJITTECH/printdrill/actions/workflows/ci.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-126455)](LICENSE)

**A hands-on DevOps lab for finding a failure that HTTP health checks miss.**

A class submits 20 print jobs. The printer worker stops. The desk still accepts requests, MongoDB still answers, and every new ticket sits in the queue. PrintDrill lets you reproduce that incident on a laptop, detect it with Prometheus and measure recovery with one or two workers.

[Kubernetes and Jenkins](#kubernetes-and-jenkins-on-windows) · [Kubernetes monitoring](#kubernetes-monitoring) · [Windows runbook](desktop/README.md) · [Learning guide](GUIDE.md) · [Incident report](INCIDENT.md) · [AWS exercise](CLOUD.md) · [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md)

![Campus print desk showing the API online and 40 completed jobs](docs/images/desk.png)

## Start and stop the complete Windows lab

Already set up Docker Desktop Kubernetes, Jenkins and monitoring? Open PowerShell in this repository and use [PrintDrill.ps1](PrintDrill.ps1). Keep the desktop and monitoring folders with it. For first-time installation, prerequisites and troubleshooting, see the [step-by-step operations guide](OPERATIONS.md).

| Command | What it does |
|---|---|
| `.\PrintDrill.ps1 start` | Starts Docker Desktop if needed, resumes Compose, Kubernetes, Jenkins and monitoring, and checks local endpoints. |
| `.\PrintDrill.ps1 status` | Inspects containers, Deployments, endpoints and local helpers without starting Docker. |
| `.\PrintDrill.ps1 stop` | Stops PrintDrill and its monitoring workloads while leaving Docker Desktop running. |
| `.\PrintDrill.ps1 stop -StopDockerDesktop` | Also shuts down Docker Desktop. This interrupts unrelated Docker workloads too. |

**Daily workflow**

1. Run `.\PrintDrill.ps1 start`. Wait for the readiness checks to finish.
2. Open the [Kubernetes desk](http://127.0.0.1:8081/), [Jenkins](http://127.0.0.1:8090/job/PrintDrill/) or [Grafana](http://127.0.0.1:3001/).
3. Run `.\PrintDrill.ps1 status` to inspect the lab. Use `.\monitoring\Verify.ps1` for deeper monitoring checks.
4. Run one of the two stop commands. Both retain the databases, Jenkins history and monitoring volumes. The next start brings stopped Deployments back with one replica.

For a smaller first exercise, start only Compose below.

## Quick start with Docker Compose

You need Git, Docker with Linux containers and Compose v2 or newer. The Docker path requires no cloud account, printer or API key. Use only synthetic jobs on a private machine.

```shell
git clone https://github.com/DEBJITTECH/printdrill.git
cd printdrill
docker compose up -d --build
docker compose ps
```

Open the [desk](http://127.0.0.1:8080), click **Send one job** and watch **Printed** increase. The first start downloads five services' images or builds them locally. Give MongoDB and Grafana time to initialize.

| Local view | What to look for |
|---|---|
| [Desk](http://127.0.0.1:8080) | Waiting and completed tickets, refreshed every second |
| [Grafana dashboard](http://127.0.0.1:3000/d/printdrill) | Queue depth, completion rate and scrape availability |
| [Prometheus alerts](http://127.0.0.1:9090/alerts) | QueueStalled and DeskUnavailable |
| [Raw metrics](http://127.0.0.1:8080/metrics) | Two gauges computed from the job collection |

Stop with `docker compose stop`. Resume with `docker compose start`. Running `docker compose down` removes containers but retains named volumes. Adding `-v` erases the lab's jobs and metric history.

## Docker Compose architecture

![Browser posts jobs to Flask. MongoDB stores them. Independent workers update queued documents. Prometheus scrapes Flask and Grafana queries Prometheus.](docs/images/architecture.svg)

1. **Accept.** The [API](app.py) validates an integer page count from 1 to 20, generates a random ticket and inserts a queued document. HTTP 202 acknowledges that write. Completion happens later.
2. **Process.** Each worker polls every two seconds. One atomic MongoDB operation selects the oldest waiting job, breaking ties by ticket ID, and marks it printed. Workers share a collection, so a second worker can service another job without a separate broker.
3. **Observe.** The API aggregates the collection by state. Prometheus scrapes it every five seconds and evaluates [two rules](monitor/alerts.yml). Grafana reads the same data using a [provisioned dashboard](monitor/dashboard.json).
4. **Recover.** A stopped worker leaves waiting documents intact. Restarting it resumes the queue. Each extra worker adds processing capacity without changing the web service.

The worker simulates completion. It never contacts printer hardware. Page count does not change processing time. Repeating a POST creates a new ticket. A physical printing service would need idempotency keys, a claim timeout, retry limits and reconciliation with the device.

## Kubernetes and Jenkins on Windows

This is the working Docker Desktop deployment. The [Windows runbook](desktop/README.md) covers installation, restarting after a reboot, scaling, troubleshooting and rollback. **Already installed the full lab?** Use [the daily start and stop commands](#start-and-stop-the-complete-windows-lab).

| Lab | Application | Where to look for evidence |
|---|---|---|
| Docker Desktop Kubernetes | [Desk on 8081](http://127.0.0.1:8081/) | [Jenkins on 8090](http://127.0.0.1:8090/job/PrintDrill/), [Grafana on 3001](http://127.0.0.1:3001/), [Prometheus on 9091](http://127.0.0.1:9091/targets) |
| Docker Compose | [Desk on 8080](http://127.0.0.1:8080/) | [Grafana on 3000](http://127.0.0.1:3000/d/printdrill), [Prometheus on 9090](http://127.0.0.1:9090/alerts) |

These links open services on your machine. The two installations have independent queues and MongoDB storage. Compose monitoring tracks the Compose app only.

### Runtime architecture

![Local browser traffic reaches an API pod through port forwarding. Both the API and worker talk to a MongoDB Service backed by a pod and a persistent volume.](docs/images/kubernetes.svg)

The [application manifests](k8s/app.yaml) run two Deployments from one image. The API accepts tickets and the worker processes them. The [MongoDB manifest](lab/mongo.yaml) separates storage from pod lifetime. The API's readiness probe checks the database, while its liveness probe checks the web process. Neither tells you whether the worker is completing tickets.

### 1. Prepare the cluster

On a fresh machine install Git for Windows, Docker Desktop with Linux containers, kubectl and Java 21. Enable Docker Desktop Kubernetes with the **kubeadm** provisioner. Clone this repository and run the following from its root in PowerShell. Use a dedicated local cluster. The sample MongoDB instance has no password.

```powershell
kubectl --context docker-desktop get nodes
kubectl --context docker-desktop get storageclass
kubectl --context docker-desktop create namespace printdrill
```

Wait for a Ready node and a default storage class. The explicit context keeps commands on Docker Desktop even if your usual cluster is Minikube. Skip resource creation if your lab already exists.

### 2. Deploy the database, API and worker

```powershell
kubectl --context docker-desktop -n printdrill create secret generic database --from-literal=uri=mongodb://mongo:27017
kubectl --context docker-desktop -n printdrill apply -f lab/mongo.yaml
kubectl --context docker-desktop -n printdrill rollout status deployment/mongo --timeout=150s
docker build -t printdrill:first .
.\desktop\Deploy.ps1 -Image printdrill:first
kubectl --context docker-desktop -n printdrill get deployments,pods,services,pvc
```

[Deploy.ps1](desktop/Deploy.ps1) renders Kustomize manifests, injects the local tag, updates the two workloads and waits for rollout. The [smoke test](desktop/check.py) posts one job to the internal API Service, then checks that **the same ticket ID** reaches the printed state in MongoDB. Expect three ready Deployments and a bound 1 GiB claim. The local image stays on Docker Desktop.

### 3. Connect Jenkins

![GitHub main is polled by Jenkins. A Windows agent tests and builds the app, applies Kubernetes manifests and verifies one ticket.](docs/images/jenkins.svg)

**Trust boundary** — the Windows agent runs with your Docker and Kubernetes permissions. Review the [desktop pipeline](desktop/Jenkinsfile) and bootstrap scripts first. If you fork this project, point the Git URL in that pipeline to your own trusted main branch before starting Jenkins. Keep the controller on loopback and never give this agent untrusted pull requests.

```powershell
docker pull jenkins/jenkins:lts-jdk21
docker run --rm -v printdrill_jenkins_home:/var/jenkins_home jenkins/jenkins:lts-jdk21 jenkins-plugin-cli --plugin-download-directory /var/jenkins_home/plugins --plugins workflow-aggregator git --latest true
.\desktop\Resume.ps1
```

Wait for plugin installation to finish before running Resume. The [controller](desktop/Start-Controller.ps1) schedules the job, a [Windows agent](desktop/Start-Agent.ps1) executes builds, and [Forward.ps1](desktop/Forward.ps1) connects localhost to the Kubernetes API workload. Follow the [private first-login instructions](desktop/README.md#1-use-the-running-lab). The first build queues automatically. Later, choose **Build Now** or merge a reviewed commit to main. Jenkins polls for changes every five minutes.

### 4. Read the build and verify the release

| Stage | What happens | Evidence |
|---|---|---|
| Checkout main | Git fetches the revision | Commit SHA in the console |
| Unit tests | A disposable test container runs without network access | Eight passing tests in the recorded run |
| Build image | Docker tags the application using the short SHA and build number | A unique local tag for both workloads |
| Deploy and verify ticket | Kubernetes rolls out the image and the API receives a synthetic job | Ticket confirmation followed by SUCCESS |

![Jenkins build 2 succeeded in 57 seconds for revision bc2cbe3659c7 on main](docs/images/jenkins-run.png)

Build **#2** deployed `printdrill:bc2cbe3659c7-b2`. The desk below shows the two tickets from the initial manual deployment and the Jenkins deployment. Your counters will increase on subsequent runs.

![Kubernetes desk after two smoke tests with no jobs waiting and two printed](docs/images/kubernetes-desk.png)

```powershell
kubectl --context docker-desktop -n printdrill get deployments -o wide
Invoke-RestMethod http://127.0.0.1:8081/stats
kubectl --context docker-desktop -n printdrill logs deployment/worker --tail=10
```

A failed test stops delivery. If rollout or ticket verification fails, the deployment script attempts to restore previously deployed image tags. It cannot undo database changes. See the [recovery section](desktop/README.md#7-roll-back-and-troubleshoot) for manual checks.

### 5. Practice a worker outage

On an idle lab, scale the worker to zero, then submit a class of 20 at **port 8081**. Check that readiness still succeeds while the queue grows. Restore two workers and watch the queue drain. Return to one after the drill.

```powershell
kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=0
# Wait for the worker to stop, then submit the batch in the browser.
Invoke-RestMethod http://127.0.0.1:8081/ready
Invoke-RestMethod http://127.0.0.1:8081/stats
kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=2
# Wait for queued to reach zero before restoring the original replica count.
kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=1
```

The [Linux Jenkinsfile](Jenkinsfile) is a separate SonarQube and Trivy exercise. The Windows job reads its definition from the local desktop folder at controller startup. It checks out application code and manifests from GitHub. Pull changes to the desktop scripts locally and restart the controller to refresh its definition.

## Kubernetes monitoring

[Step-by-step monitoring guide](monitoring/README.md) · [Dashboard JSON](monitoring/dashboards/) · [Alert definitions](monitoring/rules.yml) · [Rule tests](monitoring/rules.test.yml)

**Can the cluster be healthy while the application fails to deliver?** In the recorded drill, the node stayed Ready and the API accepted 20 tickets while no worker was available. The dashboards show how to distinguish infrastructure health from application progress.

```mermaid
flowchart LR
  K[Kubernetes API] --> S[kube-state-metrics]
  N[Docker Desktop Linux node] --> E[Node Exporter]
  S -->|workload state| P[Prometheus]
  E -->|CPU and memory| P
  A[PrintDrill API] -->|queue metrics| P
  P -->|PromQL results| G[Grafana • 3001]
  P -->|firing alerts| M[Alertmanager • 9094]
  P --> V[2 GiB persistent claim]
```

### 1. Install on the single-node Docker Desktop cluster

Deploy PrintDrill first. Use a dedicated lab cluster with a default StorageClass. From PowerShell at the repository root run the following commands. The [installer](monitoring/Install.ps1) explicitly selects docker-desktop and deploys five components into monitoring.

```powershell
.\monitoring\Install.ps1
kubectl --context docker-desktop -n monitoring get pods,svc,pvc
```

After a Windows restart, use `.\monitoring\Start.ps1` to reconnect the three loopback ports. These services are for a private lab. Grafana permits anonymous viewing and Alertmanager has no external receiver.

### 2. Verify collection and open Grafana

Allow at least one minute for initial samples, then run `.\monitoring\Verify.ps1`. It checks the five [Prometheus targets](http://127.0.0.1:9091/targets), rule evaluation health, the 16 dashboard queries and the Alertmanager API.

Open [Cluster health](http://127.0.0.1:3001/d/pd-cluster/printdrill-7c-cluster-health) to inspect the node, namespaces, storage claims, CPU, memory and scrape times. These CPU and memory panels measure Docker Desktop's Linux environment.

![Grafana cluster dashboard with one Ready node, 17 Running pods and three bound claims](docs/images/k8s-cluster.png)

### 3. Test worker and queue alerts

Follow the [controlled drill](monitoring/README.md#5-run-a-controlled-incident) when the queue is empty. Stop the worker, submit 20 synthetic jobs at port 8081 and inspect [Prometheus alerts](http://127.0.0.1:9091/alerts). The script restores the worker in a finally block.

| Signal | What it means |
|---|---|
| PrintWorkerStopped | No available worker for 30 seconds, even if the API is healthy |
| PrintQueueStalled | More than five waiting jobs with no recent completions, held for 20 seconds |
| PrintAPIDown | Prometheus cannot scrape the PrintDrill API for 30 seconds |

Six additional rules cover missing monitoring targets, node readiness, replica shortfalls, repeated container restarts, CPU and memory. The [threshold table](monitoring/README.md#4-understand-the-thresholds) explains the first check for each alert.

![Alertmanager receiving PrintQueueStalled and PrintWorkerStopped during the live drill](docs/images/k8s-alerts.png)

### 4. Confirm recovery

Open [Queue recovery](http://127.0.0.1:3001/d/pd-queue/printdrill-7c-queue-recovery). In the captured run, the completed count rose from 3 to 23, the waiting count returned to zero and both alerts cleared. [Alertmanager](http://127.0.0.1:9094/#/alerts) shows current alerts. Grafana retains the timeline through Prometheus history.

![Grafana showing the worker outage, 20 queued jobs, two firing alerts and a complete recovery](docs/images/k8s-queue.png)

These dashboards use Kubernetes data. The following exercise uses the original Compose environment on separate ports.

## Reproduce the incident with Docker Compose

Start with an empty queue and a minute of baseline metrics. Open two terminals in the repo. Avoid other submissions during the trial.

| Step | Action | Expected evidence |
|---|---|---|
| 1 | Run `docker compose stop worker` | The API still answers [readiness](http://127.0.0.1:8080/ready) |
| 2 | Run `python drill.py` and leave it paused, or click **Simulate a class of 20** once | 20 jobs waiting |
| 3 | Watch alerts for about a minute | QueueStalled fires while the API is reachable |
| 4 | Press Enter if using the script, then immediately run `docker compose start worker` in terminal two | Waiting falls to zero and printed rises by 20 |
| 5 | Repeat with `docker compose up -d --no-deps --scale worker=2 worker` for step 4 | Compare time to drain |
| 6 | Restore with `docker compose up -d --no-deps --scale worker=1 worker` | One worker remains |

The [drill script](drill.py) uses the Python standard library. Its timer includes your delay after pressing Enter. The measurements below used automated timing from the Docker restart command.

### Why the alert works

```promql
printdrill_queued > 5 and changes(printdrill_printed[30s]) == 0
```

Prometheus must see the condition hold for another 15 seconds before firing. The first clause avoids alerts on an idle printer. The second detects a lack of progress. Scrape timing affects detection. A small backlog of five or fewer jobs can stall without triggering this rule. If the scrape itself fails, the separate DeskUnavailable rule checks `up`. The local setup displays alerts in Prometheus without sending external notifications.

![Actual Grafana dashboard showing two backlog spikes, the queue draining and 40 completed jobs](docs/images/dashboard.png)

### Measured recovery

![One worker took 45.32 seconds and two workers took 23.33 seconds to drain 20 jobs](docs/images/recovery.svg)

In the [local experiment](INCIDENT.md), two workers reduced elapsed time by **48.5%**. MongoDB contained 40 distinct completed tickets at the end. Each configuration was measured once, with different restart paths. Repeat multiple trials under identical conditions before using the result to plan capacity.

## HTTP reference

| Method | Path | Response |
|---|---|---|
| POST | `/jobs` | JSON body `{"pages":2}` returns 202 and a ticket. Invalid page counts return 400. |
| GET | `/stats` | Counts by job state |
| GET | `/live` | Process responds independently of the database |
| GET | `/ready` | 200 on database ping, 503 on database failure |
| GET | `/metrics` | Prometheus exposition format |

## Test and deploy

```shell
python -m venv .venv
# PowerShell
.\.venv\Scripts\python.exe -m pip install -r dev.txt
.\.venv\Scripts\python.exe -m pytest -q
# Linux or macOS
.venv/bin/python -m pip install -r dev.txt
.venv/bin/python -m pytest -q
```

The unit suite uses a mock database. [GitHub Actions](.github/workflows/ci.yml) adds a real MongoDB integration check. The Windows Jenkins job runs independently of GitHub Actions. The following extensions require separate setup.

| Exercise | Files and scope |
|---|---|
| Local operations | [Compose](compose.yaml), [Dockerfile](Dockerfile), [monitoring](monitor/) |
| Quality and image scanning | [Jenkinsfile](Jenkinsfile) requires a separately configured trusted agent |
| Kubernetes | [App manifests](k8s/), [local MongoDB, HPA and monitoring examples](lab/) |
| GitOps | [Argo CD application](lab/argocd.yaml) points to this repo. Change it to your fork before syncing. |
| AWS | [Terraform](infra/) provisions billable resources. Read the [cost and teardown guide](CLOUD.md) first. |

## Boundaries and project policies

The print desk has no end-user authentication, TLS or per-user isolation. It uses a single MongoDB instance and scans the collection for metrics. Keep it private. Do not put student information, real files or credentials in this lab.

Original project files are available under the [MIT License](LICENSE). See [third-party notices](THIRD_PARTY.md), [data handling](PRIVACY.md), [security reporting](SECURITY.md), [contribution rules](CONTRIBUTING.md) and [community standards](CODE_OF_CONDUCT.md).
