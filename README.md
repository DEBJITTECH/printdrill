# PrintDrill

[![CI](https://github.com/DEBJITTECH/printdrill/actions/workflows/ci.yml/badge.svg)](https://github.com/DEBJITTECH/printdrill/actions/workflows/ci.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-126455)](LICENSE)

**A hands-on DevOps lab for finding a failure that HTTP health checks miss.**

A class submits 20 print jobs. The printer worker stops. The desk still accepts requests, MongoDB still answers, and every new ticket sits in the queue. PrintDrill lets you reproduce that incident on a laptop, detect it with Prometheus and measure recovery with one or two workers.

[Learning guide](GUIDE.md) · [Incident report](INCIDENT.md) · [AWS exercise](CLOUD.md) · [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md)

![Campus print desk showing the API online and 40 completed jobs](docs/images/desk.png)

## Run it locally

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

## Architecture

![Browser posts jobs to Flask. MongoDB stores them. Independent workers update queued documents. Prometheus scrapes Flask and Grafana queries Prometheus.](docs/images/architecture.svg)

1. **Accept.** The [API](app.py) validates an integer page count from 1 to 20, generates a random ticket and inserts a queued document. HTTP 202 acknowledges that write. Completion happens later.
2. **Process.** Each worker polls every two seconds. One atomic MongoDB operation selects the oldest waiting job, breaking ties by ticket ID, and marks it printed. Workers share a collection, so a second worker can service another job without a separate broker.
3. **Observe.** The API aggregates the collection by state. Prometheus scrapes it every five seconds and evaluates [two rules](monitor/alerts.yml). Grafana reads the same data using a [provisioned dashboard](monitor/dashboard.json).
4. **Recover.** A stopped worker leaves waiting documents intact. Restarting it resumes the queue. Each extra worker adds processing capacity without changing the web service.

The worker simulates completion. It never contacts printer hardware. Page count does not change processing time. Repeating a POST creates a new ticket. A physical printing service would need idempotency keys, a claim timeout, retry limits and reconciliation with the device.

## Reproduce the incident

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

The unit suite uses a mock database. [GitHub Actions](.github/workflows/ci.yml) adds a real MongoDB integration check. The other deployment paths are guided exercises, separate from the tested local Compose stack.

```mermaid
flowchart LR
  PR[Pull request] --> CI[GitHub Actions]
  CI --> Tests[Unit tests and Docker build]
  Tests --> Check[MongoDB integration check]
  Source[Trusted branch] --> Jenkins[Optional Jenkins pipeline]
  Jenkins --> Gate[SonarQube gate]
  Gate --> Scan[Docker build and Trivy]
  Scan -. Manual publish .-> Registry[Image registry]
  Registry -. Commit image tag .-> Git[Kustomize in Git]
  Git --> Argo[Manual Argo CD sync]
  Argo --> K8s[Kubernetes]
  TF[Optional Terraform] --> AWS[AWS EKS and ECR]
```

| Exercise | Files and scope |
|---|---|
| Local operations | [Compose](compose.yaml), [Dockerfile](Dockerfile), [monitoring](monitor/) |
| Quality and image scanning | [Jenkinsfile](Jenkinsfile) requires a separately configured trusted agent |
| Kubernetes | [App manifests](k8s/), [local MongoDB, HPA and monitoring examples](lab/) |
| GitOps | [Argo CD application](lab/argocd.yaml) points to this repo. Change it to your fork before syncing. |
| AWS | [Terraform](infra/) provisions billable resources. Read the [cost and teardown guide](CLOUD.md) first. |

## Boundaries and project policies

The local stack has no end-user authentication, TLS or per-user isolation. It uses a single MongoDB instance and scans the collection for metrics. Keep it private. Do not put student information, real files or credentials in this lab.

Original project files are available under the [MIT License](LICENSE). See [third-party notices](THIRD_PARTY.md), [data handling](PRIVACY.md), [security reporting](SECURITY.md), [contribution rules](CONTRIBUTING.md) and [community standards](CODE_OF_CONDUCT.md).
