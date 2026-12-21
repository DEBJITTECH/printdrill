# Data handling for this lab

Use synthetic data only. The form submits a page count. The API generates a random ticket, records a creation timestamp and state, and adds a completion timestamp when processed. There is no document upload or physical print service.

MongoDB stores job records in the data volume. API and worker logs include ticket IDs. Prometheus stores aggregate metrics and scrape metadata in the metrics volume. Runtime, browser and hosting logs may retain additional connection information. Anyone with local access to these services may see lab data.

Jobs have no automatic expiry. Stopping Compose preserves data. To remove the disposable Compose volumes, verify the project with `docker compose ps` and use `docker compose down -v` only when erasure is intended. This does not remove external backups, exported logs, screenshots or separate Kubernetes resources.

GitHub issues and pull requests are public. Redact identifiers, private URLs, credentials and student information before sharing evidence. GitHub, registries, cloud platforms and other services apply their own terms and privacy policies.

Using this software with real student records or a public service changes the risk. Review applicable local requirements for data processing, consent or other lawful authority, access, retention, deletion, incident response and service providers with the responsible institution before collecting any real data. This lab carries no regulatory certification.
