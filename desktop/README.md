# PrintDrill on Docker Desktop Kubernetes with Jenkins

For daily use of the complete installed lab, see the [single start and stop script](../OPERATIONS.md). The component-specific steps below cover setup and troubleshooting.

A Windows lab for learning how a Git commit becomes a running service. All commands use PowerShell. Run them from the PrintDrill repository root, the folder containing app.py, k8s, lab and desktop. This guide and its companion scripts live in desktop. Keep that directory in place because Jenkins mounts it read-only.

## 1. Use the running lab

| Open | Purpose |
|---|---|
| [Kubernetes desk](http://127.0.0.1:8081/) | Submit synthetic print jobs to the new cluster |
| [Queue counters](http://127.0.0.1:8081/stats) | Compare waiting and completed jobs |
| [Jenkins job](http://127.0.0.1:8090/job/PrintDrill/) | Build history, changes, manual triggers |
| [Successful build 2](http://127.0.0.1:8090/job/PrintDrill/2/console) | Read each command and its result |
| [Original Compose desk](http://127.0.0.1:8080/) | Separate database and workers for the earlier exercise |

Sign in as **printadmin**. To reveal the randomly generated initial password, run this on your own computer in a private terminal. Keep the output out of screenshots, chat and Git.

```powershell
docker exec printdrill-jenkins cat /var/jenkins_home/printdrill-first-login
```

Change the password in your Jenkins user security settings and store it in a password manager. The command only displays the initial value. Anonymous API access is denied. Jenkins listens on loopback and the controller has zero executors. Anyone who can administer Jenkins can run commands as the Windows account behind its build agent. Keep this a trusted, single-user lab.

**After restarting Windows**, start Docker Desktop, wait for Kubernetes to report Running, then run the following from the project root.

```powershell
.\desktop\Resume.ps1
Invoke-RestMethod http://127.0.0.1:8081/ready
```

The controller has a Docker restart policy. The agent and port forwarder are user-session processes. Resume starts missing helpers. Use Java 21 on PATH or supply the path explicitly. The original lab also supports a portable runtime in the surrounding workspace. To use a different installation, pass `-Java 'C:\path\to\bin\java.exe'`. The first connection may need several seconds. If the port is occupied, check its owner before starting another forwarder.

## 2. Follow a commit through the system

```mermaid
flowchart TD
  G[GitHub main] -->|poll every 5 minutes| J[Jenkins controller :8090]
  J -->|job over WebSocket| W[Windows agent desk-win]
  W --> T[Run eight tests in an isolated container]
  T -->|pass| I[Build local image tagged with commit and build]
  I --> K[Render manifests and apply to docker-desktop]
  K --> A[API Deployment]
  K --> P[Worker Deployment]
  U[Browser :8081] --> F[kubectl port-forward]
  F --> A
  A --> M[MongoDB Service]
  P --> M
  M --> V[MongoDB pod and persistent volume]
  W -->|submit and verify ticket| A
```

**Continuous integration** checks whether a revision builds and passes its tests. **Continuous delivery to this lab** means Jenkins also replaces the running app automatically after those checks. No registry or AWS account is involved. GitHub Actions still runs separately. Jenkins does not wait for its result.

The controller schedules builds and stores logs. The agent runs Git, Docker, PowerShell and kubectl locally. The two communicate over a WebSocket so an additional inbound TCP port is unnecessary. The controller has no Docker socket mount. Its persistent volume is printdrill_jenkins_home. The Windows agent works in %LOCALAPPDATA%\PrintDrillLab. Keep that directory private.

The pipeline is [desktop/Jenkinsfile](Jenkinsfile), installed by [job.groovy](job.groovy) at controller startup. The root Jenkinsfile is a different Linux exercise for SonarQube and Trivy. Those scans are not part of this running job. Editing the job through Jenkins is temporary because the local definition is reapplied on restart. The app source comes from GitHub main. Uncommitted local changes are not deployed by a build.

## 3. Inspect Kubernetes before changing anything

```powershell
docker desktop kubernetes status
kubectl config current-context
kubectl --context docker-desktop get nodes
kubectl --context docker-desktop -n printdrill get deployments,pods,services,pvc
kubectl --context docker-desktop -n printdrill get deployments -o wide
```

The demonstration machine used minikube as its default context. Every lab command explicitly selects docker-desktop. A **context** chooses the cluster and credentials. A **namespace** groups related resources inside it. This setup uses the Docker Desktop kubeadm single node, Kubernetes v1.34.1 at setup time.

| Object | Why it exists | Expected state |
|---|---|---|
| Node | Runs containers scheduled by Kubernetes | Ready |
| Deployment | Reconciles the desired replica count and manages releases | api, worker and mongo each 1/1 |
| Pod | A replaceable instance of the application | Three running in steady state |
| ClusterIP Service | Stable DNS and routing to matching pods | api:8080 and mongo:27017 |
| Secret | Supplies the internal Mongo URI to API and worker | database, key uri |
| PersistentVolumeClaim | Requests disk independently of a pod's lifetime | mongo-data, 1 GiB, Bound |
| Readiness probe | Tests the API and database before receiving traffic | /ready returns ready |
| Liveness probe | Detects an unresponsive API process | /live returns alive |

The URI uses MongoDB without authentication on a dedicated local cluster. A Kubernetes Secret is a delivery mechanism, not encryption by itself. The local hostpath volume survives pod replacement, but it is neither a backup nor replicated storage. **Never reset the cluster as a routine startup step.**

## 4. Reproduce the installation on a fresh Windows machine

Skip this section on the running installation. Install Docker Desktop with Linux containers, Git for Windows, kubectl, PowerShell and Java 21. Enable Kubernetes with the **kubeadm** provisioner and check that docker-desktop is Ready. This recipe assumes Docker Desktop can see locally built images. For a kind-based cluster you would need a separate image loading or registry step.

Clone the [project](https://github.com/DEBJITTECH/printdrill) and open its root in PowerShell. The desktop folder is included. If using a fork, update the Git URL in desktop/Jenkinsfile to your trusted main branch before launch. Use a clean cluster, an unused printdrill namespace and a fresh Jenkins volume. Check for a default StorageClass first.

```powershell
kubectl --context docker-desktop get storageclass
kubectl --context docker-desktop create namespace printdrill
kubectl --context docker-desktop -n printdrill create secret generic database --from-literal=uri=mongodb://mongo:27017
kubectl --context docker-desktop -n printdrill apply -f lab/mongo.yaml
kubectl --context docker-desktop -n printdrill rollout status deployment/mongo --timeout=150s
docker build -t printdrill:first .
.\desktop\Deploy.ps1 -Image printdrill:first
```

The first commands bootstrap stateful resources. The deployment script renders the k8s directory with **Kustomize**, replaces the two application image references and sends the desired state to Kubernetes. No source YAML is edited. It waits for both rollouts and runs [check.py](check.py) through kubectl exec inside the API pod. The check posts a two-page job through the internal Service and looks for that exact ticket in MongoDB for up to a minute.

Install Jenkins' Git and Pipeline plugins in a dedicated volume before starting the controller. Download time depends on mirror availability. Wait for Done before continuing.

```powershell
docker pull jenkins/jenkins:lts-jdk21
docker run --rm -v printdrill_jenkins_home:/var/jenkins_home jenkins/jenkins:lts-jdk21 jenkins-plugin-cli --plugin-download-directory /var/jenkins_home/plugins --plugins workflow-aggregator git --latest true
.\desktop\Resume.ps1
docker logs --tail 30 printdrill-jenkins
```

[Start-Controller.ps1](Start-Controller.ps1) binds Jenkins to 127.0.0.1:8090. [bootstrap.groovy](bootstrap.groovy) configures private sign-in and a single exclusive agent. [Start-Agent.ps1](Start-Agent.ps1) gets the matching Java agent from the controller, protects the runtime directory with Windows permissions and connects desk-win. [Forward.ps1](Forward.ps1) forwards local port 8081 to service/api and retries when a rollout replaces its pod. The first job queues automatically.

## 5. Run CI/CD yourself

1. Open Jenkins → PrintDrill → **Build Now**. Open the new build and select **Console Output**.
2. **Checkout main** fetches the trusted GitHub main branch. The job derives the tag from the first 12 commit characters plus the Jenkins build number. This gives each build a distinct local image.
3. **Unit tests** copies only the test inputs into a build context. [Test.Dockerfile](Test.Dockerfile) installs test dependencies. The resulting container runs pytest without network access. Dependencies are downloaded at image build time. A nonzero exit stops the release.
4. **Build image** packages the production code with the root Dockerfile. Check the tag in the log and inspect it with `docker image ls printdrill`.
5. **Deploy and verify ticket** updates both Deployments, waits for them and checks that a new job actually completes. A passing health probe alone cannot establish worker progress. A build adds one synthetic ticket.
6. Look for **Finished: SUCCESS**. Refresh the Kubernetes desk. The forwarder can briefly disconnect when the old API pod exits. Wait a few seconds and refresh.

To exercise automatic delivery, merge a reviewed, harmless change such as a desk heading into your GitHub main branch. The Jenkins schedule H/5 * * * * checks for revisions about every five minutes. It does not rebuild unchanged code on each poll. Inspect the job's polling log and build console. Keep untrusted PRs away from this agent. It has the user's Docker and kubectl access. Disable the job in Jenkins if you do not want automatic deployments.

## 6. Diagnose a working API with a stopped worker

Run only when there is no deployment in progress. A Jenkins deployment restores the manifest's replica count of one.

```powershell
kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=0
kubectl --context docker-desktop -n printdrill get pods
Invoke-RestMethod http://127.0.0.1:8081/ready
```

Once the worker is gone, send 20 jobs from **port 8081**. Check /stats, then recover with two workers.

```powershell
Invoke-RestMethod http://127.0.0.1:8081/stats
kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=2
kubectl --context docker-desktop -n printdrill logs -l app=worker --prefix --tail=10
Invoke-RestMethod http://127.0.0.1:8081/stats
```

Wait for queued to reach zero. Confirm printed increased by 20. Restore one worker with `kubectl --context docker-desktop -n printdrill scale deployment/worker --replicas=1`. The previous Grafana dashboard on port 3000 and Prometheus on 9090 still monitor Compose. Use [Kubernetes metrics](http://127.0.0.1:8081/metrics) here. Use the [Kubernetes monitoring guide](../monitoring/README.md) for the separate dashboards on port 3001 and Alertmanager on 9094. HPA remains optional.

## 7. Roll back and troubleshoot

The deployment script records previous image tags before applying changes. If rollout or ticket verification fails it attempts to restore the previous application images and fails the build. It does not restore data, Services or other configuration. Keep the previous images in Docker. No rollback is available on a first install.

```powershell
kubectl --context docker-desktop -n printdrill rollout history deployment/api
kubectl --context docker-desktop -n printdrill rollout history deployment/worker
kubectl --context docker-desktop -n printdrill get events --sort-by=.lastTimestamp
kubectl --context docker-desktop -n printdrill logs deployment/api --tail=20
kubectl --context docker-desktop -n printdrill logs deployment/worker --tail=20
```

For an intentional rollback, first check history and verify the desired image exists locally. Choose a known-good tag and run `.\desktop\Deploy.ps1 -Image printdrill:YOUR_TAG` from the matching reviewed checkout. Revert the bad change in Git as well so the next build does not reintroduce it.

| Symptom | First action |
|---|---|
| Jenkins waiting for an executor | Check desk-win under Nodes, run Resume.ps1 and read %LOCALAPPDATA%\PrintDrillLab\agent.err |
| Checkout fails on a Git configuration value | Use the supplied job definition. It clears the inherited Git configuration count and reads the revision from the Git checkout result. |
| ImagePullBackOff | Compare the tag in the Deployment with docker image ls. Check Docker Desktop's kubeadm context and local image store. |
| PVC Pending | Check the default StorageClass, then describe pvc/mongo-data. |
| Desk disconnected | Check API readiness and the listener on 8081, then rerun Resume.ps1. |
| Job submitted but no completion | Check worker replicas, logs, MongoDB and existing queue depth. The smoke check allows 60 seconds. |

To pause Jenkins, disable or finish active builds before running `docker stop printdrill-jenkins`. The Windows agent may try to reconnect. Sign out to end session helpers. For a temporary pause of the application, scale api and worker to zero while the job is disabled. Restore each to one later. Deleting the namespace or resetting Docker Desktop can erase MongoDB data.

## Verification record

The first Jenkins checkout exposed a Windows Git environment issue and did not deploy. Build 2 checked out bc2cbe3659c7, passed eight tests, deployed printdrill:bc2cbe3659c7-b2 to both workloads and completed its synthetic ticket. An earlier manual deployment also completed one ticket. The API showed two completions and no waiting jobs after the rollout. This verifies the local delivery path. A GitHub-triggered change and a forced rollback were not exercised.
