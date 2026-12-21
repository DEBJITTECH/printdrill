# PrintDrill | Campus print queue recovery lab

A class submits 20 assignments right before a deadline. The printer stops. The website still looks healthy. Can you detect the stall, keep accepting jobs and prove the queue recovered?

This is a simulated printer. No student names, files, payments, external APIs or real printer are needed. Use dummy data only. The dashboard and API are private lab services without sign-in. Keep them on localhost. Start with the first three days, then work down the guide. Budget 60–90 minutes per day, longer for cloud setup.

## What runs where

```mermaid
flowchart LR
 U[Browser] --> A[Flask API]
 A --> M[(MongoDB)]
 W[Printer worker] -->|atomically complete oldest job| M
 P[Prometheus] -->|scrape every 5 seconds| A
 G[Grafana] --> P
```

The API returns HTTP 202 and a ticket once MongoDB accepts a job. One worker changes one queued document to printed every two seconds, regardless of page count. Two workers compete for the next waiting job. A single atomic database operation prevents both from marking the same ticket. This does not guarantee exactly-once physical printing or deduplicate repeated POST requests. A real printer would need retries, leases and idempotency.

**Included** — Python app, live dashboard, tests, Docker Compose, Prometheus rules, Grafana panels, a recovery script, GitHub Actions, Jenkins, Kustomize manifests, Argo CD example and AWS Terraform starter. Only the local Compose stack is needed for days 1–3. The later exercises require separate setup. [Cloud guide](CLOUD.md) · [Incident report template](INCIDENT.md)

## Day 1 · Get your first request working

Use Windows PowerShell in the folder containing this guide. Start Docker Desktop in Linux container mode. If the app is already running, begin with the second command.

```powershell
docker compose up -d --build
docker compose ps
Invoke-RestMethod http://127.0.0.1:8080/ready
Invoke-RestMethod http://127.0.0.1:8080/stats
```

Open [the desk](http://127.0.0.1:8080), [Grafana](http://127.0.0.1:3000/d/printdrill) and [alerts](http://127.0.0.1:9090/alerts). Let Grafana initialize on first start. Send one job. Printed should rise by one. Check `docker compose logs --tail 15 api worker` and match the ticket in both services. Mongo has no published host port. The API uses the Compose DNS name mongo, not localhost, to reach it.

**Learn by changing something.** In app.py change the maximum pages to 30, update the error message and boundary tests, rebuild, then revert or keep the feature on a branch. Explain why rebuilding the image was necessary.

## Day 2 · Test locally and learn Git

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r dev.txt
.\.venv\Scripts\python.exe -m pytest -q
```

Python 3.13 or 3.14 works for the lab. Tests use a simulated database. For a Docker-free preview, stop the Compose API first, then run `.\.venv\Scripts\python.exe app.py demo`. This separate demo forgets jobs on exit and cannot reproduce the independent worker outage. Press Ctrl+C to stop it.

Fork this repository and clone your fork if you want to publish your own exercises. In the clone, confirm that origin points to your own account.

```powershell
git remote -v
git switch -c lab/queue-recovery
```

## Day 3 · Run the outage experiment

Use two PowerShell terminals in this directory. Close other submitters. Wait for Waiting to reach zero and let Prometheus collect a minute of normal data. Leave the desk open, but avoid submitting extra jobs.

1. In terminal A run `docker compose stop worker`, then `python drill.py`. The script creates 20 tickets and pauses. If Python is missing, click the class button once instead and record counts manually.
2. Open [Prometheus alerts](http://127.0.0.1:9090/alerts). Wait about 60 seconds. QueueStalled should fire while /ready still returns ready. Check `docker compose ps -a`. Save a screenshot. No external notification is configured.
3. Press Enter in A, then immediately run `docker compose start worker` in B. A measures elapsed time including your delay. Verify a PASS and that the alert clears. Capture Grafana with the plateau and downward slope.
4. Repeat from zero waiting. At recovery run `docker compose up -d --no-deps --scale worker=2 worker` instead. Restore one with `docker compose up -d --no-deps --scale worker=1 worker`. Record both times in [INCIDENT.md](INCIDENT.md).

**Success criteria** — 20 distinct acknowledgements, 20 waiting while stopped, 20 additional completions after recovery, zero waiting, alert resolved. Aim for under 60 seconds with one worker and under 35 with two. These are targets. Compute speedup as one-worker time divided by two-worker time. Counts are a sanity check. To reconcile individual tickets, compare the queued and printed IDs in the logs.

```powershell
docker compose logs --since 10m api worker
docker compose exec mongo mongosh --quiet --eval "db.getSiblingDB('printdrill').jobs.countDocuments({})"
```

## Day 4 · CI, quality and security

Push your report branch with `git add INCIDENT.md`, `git commit -m "Document outage and recovery"` and `git push -u origin lab/queue-recovery`. Open a PR. GitHub Actions runs tests, builds the image and checks a real MongoDB round trip on an isolated runner. Inspect the Actions tab. Deliberately change an expected count on a practice branch, confirm the check fails, then fix it before merging.

For Jenkins practice, use a dedicated trusted Linux lab agent labelled printdrill with Git, Python 3.13, venv, Docker, Trivy and sonar-scanner on PATH. Use a separate machine or VM if running untrusted jobs. Docker access is highly privileged. Install the Git, Pipeline and SonarQube Scanner plugins. Add a SonarQube server named sonar with a scoped token in Jenkins credentials. Create project printdrill, configure its webhook to your Jenkins URL ending in /sonarqube-webhook/ and create a Pipeline from SCM using Jenkinsfile. Build a trusted branch. Check that the gate completes and inspect Trivy findings. The pipeline stops for fixable high or critical findings. Review unresolved findings separately. Use OWASP Dependency-Check as an additional report if studying that tool. [Setup](https://jeremylong.github.io/DependencyCheck/dependency-check-cli/arguments.html)

The starter does not publish images automatically. Keep publishing behind an approved main branch and short-lived registry credentials. Pin image digests, Actions commits and transitive Python packages before sharing a hardened version.

## Day 5 · Kubernetes locally

Enable a disposable local Kubernetes cluster in Docker Desktop. Confirm your context is docker-desktop and the cluster has a default storage class. Use this isolated cluster only for the unauthenticated lab database. If using kind instead, load the local image into it with `kind load docker-image printdrill:lab` and use that cluster's context. Keep Compose running on 8080 and use 8081 for Kubernetes.

```powershell
kubectl config current-context
kubectl get nodes
kubectl get storageclass
docker build -t printdrill:lab .
kubectl create namespace printdrill
kubectl -n printdrill create secret generic database --from-literal=uri=mongodb://mongo:27017
kubectl -n printdrill apply -f lab/mongo.yaml
kubectl -n printdrill apply -k k8s
kubectl -n printdrill get pods,pvc
kubectl -n printdrill rollout status deployment/api
kubectl -n printdrill port-forward svc/api 8081:8080
```

Open http://127.0.0.1:8081. In a second terminal use `kubectl -n printdrill scale deployment worker --replicas=0`, submit a batch, then scale to 2. Check `kubectl -n printdrill logs -l app=worker --prefix`. Restore 1. Delete one worker pod by its name and watch the Deployment replace it. The PVC keeps data across Mongo pod replacement on the same functioning storage. This single instance has no high availability.

## Day 6 · Scaling and monitoring

Install [Metrics Server](https://github.com/kubernetes-sigs/metrics-server) if needed. Once `kubectl top pods -n printdrill` works, apply `kubectl -n printdrill apply -f lab/hpa.yaml` and watch `kubectl get hpa -n printdrill -w`. API CPU scaling is separate from worker throughput. Explain why a stalled queue can occur with low API CPU. As a stretch exercise, use KEDA with a Prometheus queue-depth query to scale workers.

For Docker Desktop, follow the [standalone Kubernetes monitoring lab](monitoring/README.md). It includes two Grafana dashboards, Alertmanager and a worker outage exercise.

**Alternative for a separate cluster only.** The following Helm exercise uses Prometheus Operator and the same monitoring namespace and ports. Skip it if you installed the standalone stack.

```powershell
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install obs prometheus-community/kube-prometheus-stack -n monitoring --create-namespace
kubectl -n printdrill apply -f lab/monitor.yaml
kubectl -n monitoring port-forward svc/obs-kube-prometheus-stack-prometheus 9091:9090
```

Check Targets and Rules at http://127.0.0.1:9091. Query `max(printdrill_queued{namespace="printdrill"})`. All replicas read the same collection, so summing would double count. If missing, check release labels and monitor namespace selection. For central logs, add [Grafana Alloy and Loki](https://grafana.com/docs/loki/latest/send-data/alloy/) and search for a ticket from submission to completion.

## Day 7 · GitOps and rollback

Use a registry your cluster can read. For example, create a public Docker Hub repository for this dummy app only. Replace YOUR_ID with your Docker Hub account. Use an immutable commit tag.

```powershell
$tag = git rev-parse --short=12 HEAD
docker login
docker tag printdrill:lab "YOUR_ID/printdrill:$tag"
docker push "YOUR_ID/printdrill:$tag"
```

Set newName in k8s/kustomization.yaml to YOUR_ID/printdrill and newTag to the quoted commit tag. Commit via PR. Install [Argo CD](https://argo-cd.readthedocs.io/en/stable/getting_started/) on the lab cluster. Check the repoURL and branch in lab/argocd.yaml. Configure read-only repository access for private repos. Keep Mongo and the database secret in place. Run `kubectl apply -f lab/argocd.yaml`, open Argo CD and inspect the diff before manual Sync. Verify Synced and Healthy. No automatic pruning is enabled.

Change the desk title, build and publish a second commit tag, update the manifest, merge and sync. To roll back, revert the manifest change in Git, merge and sync again. Verify the old title returns. Avoid reusing a tag. HPA may change the replica count, so omit replicas from the API manifest when making HPA permanent.

## Days 8–10 · Cloud and portfolio

Follow [CLOUD.md](CLOUD.md) only if you want a paid AWS exercise. You can complete the portfolio locally. Include a diagram, green CI run, two recovery measurements, a Grafana screenshot, a rollback and one honest limitation. Record a two-minute demo showing the site staying available while processing stops.

## Troubleshooting and cleanup

| Symptom | First check |
|---|---|
| Port already in use | Inspect docker ps and change the host-side port. Update drill.py if changing 8080. |
| Dashboard empty | Visit http://127.0.0.1:9090/targets and check API logs. Wait for two scrapes. |
| Worker seems stuck | Check worker logs, database health and the Mongo URI. |
| ImagePullBackOff | Load the image into the cluster or use an accessible registry tag. |
| PVC Pending | Check the default storage class and describe the claim. |
| Argo shows drift | Compare Git to live replicas, especially after scaling. |

Run `docker compose stop` to pause and `docker compose start` to resume. Use `docker compose down` to remove the containers and retain the data volumes. Only add -v if you intentionally want to erase local jobs and metric history. For Kubernetes, confirm the context, remove the Argo application first, then delete only your disposable printdrill namespace if you no longer need its data. Uninstall the obs Helm release separately if installed for this lab.
