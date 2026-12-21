# Third-party notices

The [MIT license](LICENSE) applies to original PrintDrill material. Other projects retain their own copyrights, licenses and trademarks. References to tools do not imply endorsement. The Jenkins screenshot shows a local build in the [Jenkins](https://www.jenkins.io/project/license/) interface. The dashboard screenshot shows the Grafana interface with synthetic PrintDrill measurements.

## Direct Python dependencies

The table records license identifiers from the Python distributions used for this lab. Exact versions are in [requirements.txt](requirements.txt) and [dev.txt](dev.txt). See [upstream license texts](docs/python-licenses.txt).

| Package | License | Purpose |
|---|---|---|
| Flask | BSD-3-Clause | HTTP application |
| PyMongo | Apache-2.0 | MongoDB driver |
| Waitress | ZPL-2.1 | WSGI server |
| mongomock | ISC | Local demo and tests |
| pytest and pytest-cov | MIT | Tests and coverage |
| PyYAML | MIT | YAML tooling |

## Separately obtained software

Compose downloads images separately. The repository does not bundle the image binaries. Check the actual tags and digests before distribution.

- [MongoDB Community Server](https://www.mongodb.com/legal/licensing/server-side-public-license/faq) uses SSPL terms. Review these before providing a database service to others.
- [Grafana OSS](https://grafana.com/licensing/) uses AGPL terms. Review corresponding source obligations for modifications and distribution.
- The Kubernetes stack also references [Alertmanager](https://github.com/prometheus/alertmanager), [Node Exporter](https://github.com/prometheus/node_exporter) and [kube-state-metrics](https://github.com/kubernetes/kube-state-metrics). These projects use Apache-2.0.
- [Prometheus](https://github.com/prometheus/prometheus/blob/main/LICENSE) uses Apache-2.0.
- [Python](https://docs.python.org/3/license.html), its base operating system and system packages have separate notices. [Docker Desktop](https://www.docker.com/legal/docker-subscription-service-agreement/) has separate subscription terms.
- Optional tools and services including [Terraform](https://www.hashicorp.com/en/license), AWS, Kubernetes, Helm, Jenkins, SonarQube, Argo CD, GitHub Actions, Trivy and their plugins, modules and providers have independent terms. Review the version and edition you use.

## Before redistributing a build

Record immutable versions, inventory transitive packages and OS components, review their license texts and required notices, and include applicable source offers and attributions. For example, generate a starting inventory with `trivy image --format cyclonedx --output sbom.json printdrill:lab`. Review that inventory separately for each dependency image. This document covers direct packages and selected external tools. It is not an exhaustive compliance audit.
