$ErrorActionPreference = 'Stop'
$agentPath = Join-Path $env:LOCALAPPDATA 'PrintDrillLab\agent'
$tools = (Resolve-Path $PSScriptRoot).Path
$exists = docker ps -a --filter 'name=^/printdrill-jenkins$' --format '{{.Names}}'
if ($exists) {docker start printdrill-jenkins; return}
docker run -d --name printdrill-jenkins --restart unless-stopped `
  -p 127.0.0.1:8090:8080 `
  -e "DESK_AGENT_HOME=$agentPath" `
  -e "JAVA_OPTS=-Djenkins.install.runSetupWizard=false -Xmx512m" `
  -v printdrill_jenkins_home:/var/jenkins_home `
  --mount "type=bind,source=$tools,target=/opt/desk,readonly" `
  --mount "type=bind,source=$tools\bootstrap.groovy,target=/var/jenkins_home/init.groovy.d/10-bootstrap.groovy,readonly" `
  --mount "type=bind,source=$tools\job.groovy,target=/var/jenkins_home/init.groovy.d/20-job.groovy,readonly" `
  jenkins/jenkins:lts-jdk21
if ($LASTEXITCODE) {throw 'Jenkins startup failed'}
