import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition
def j = Jenkins.get()
def job = j.getItem("PrintDrill") ?: j.createProject(WorkflowJob,"PrintDrill")
job.description = 'Trusted main only. Docker Desktop Kubernetes / printdrill namespace.'
job.definition = new CpsFlowDefinition(new File('/opt/desk/Jenkinsfile').getText('UTF-8'),true)
job.save()
def key = new File(j.rootDir,'desk-win.key')
key.text = j.getNode('desk-win').toComputer().getJnlpMac()
key.setReadable(false,false)
key.setReadable(true,true)
println("PrintDrill Pipeline installed")
if (job.nextBuildNumber == 1 && !job.isInQueue()) {job.scheduleBuild2(5)}
