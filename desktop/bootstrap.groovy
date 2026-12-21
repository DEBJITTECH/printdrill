import jenkins.model.Jenkins
import hudson.model.*
import hudson.security.*
import hudson.slaves.*
import jenkins.slaves.JnlpAgentReceiver
import java.security.SecureRandom

def j = Jenkins.get()
def home = j.rootDir
def pass = new File(home,"printdrill-first-login")
if (!(j.securityRealm instanceof HudsonPrivateSecurityRealm)) {
    def realm = new HudsonPrivateSecurityRealm(false)
    def bytes = new byte[24]
    new SecureRandom().nextBytes(bytes)
    def password = bytes.encodeHex().toString()
    pass.text = password
    pass.setReadable(false,false)
    pass.setReadable(true,true)
    realm.createAccount("printadmin",password)
    j.setSecurityRealm(realm)
    def strategy = new FullControlOnceLoggedInAuthorizationStrategy()
    strategy.setAllowAnonymousRead(false)
    j.setAuthorizationStrategy(strategy)
}
j.numExecutors = 0
if (j.getNode('desk-win') == null) {
    def agent = new DumbSlave('desk-win',System.getenv('DESK_AGENT_HOME'),new JNLPLauncher())
    agent.setNumExecutors(1)
    agent.setLabelString('printdrill-windows')
    agent.setMode(Node.Mode.EXCLUSIVE)
    j.addNode(agent)
}
j.save()
println("PrintDrill local controller initialized")
