# Security policy

The main branch is the maintenance target. Use the newest reviewed commit. There is no guaranteed response time.

## Report a concern privately

Use [GitHub private vulnerability reporting](https://github.com/DEBJITTECH/printdrill/security/advisories/new). Include the commit, affected component, expected behavior and a minimal description using synthetic data. Redact tokens, personal information, IP addresses and logs. If the private form is unavailable, open a general issue asking for a private channel without revealing sensitive details.

Only test systems you own or have explicit permission to test. Stop if unrelated data appears. Avoid disruptive tests on shared systems. Do not post vulnerabilities in public PRs.

## Lab assumptions

- Bind local services to loopback. MongoDB in this lab has no authentication. Grafana allows anonymous viewing. Keep other workloads off the lab network.
- Anyone who can reach the API can submit jobs. Run the Kubernetes examples on a dedicated disposable cluster. A Secret object alone does not provide encryption at rest.
- Use a dedicated Jenkins agent for trusted branches. Never run unreviewed PR code with Docker socket access or cloud credentials.
- Before any shared deployment, add identity checks, quotas, TLS, network controls, retention limits, backups, reviewed image digests and a dependency update process.
- If a credential is exposed, revoke or rotate it immediately. Removing it from a file does not remove it from Git history.
