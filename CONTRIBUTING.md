# Contributing to PrintDrill

1. Read the [community standards](CODE_OF_CONDUCT.md) and [security policy](SECURITY.md). Use a private report for security concerns.
2. Fork the repository, clone your fork and create a focused branch from main. Discuss significant changes in an issue first.
3. Keep the local exercise reproducible without a cloud account. Use synthetic test fixtures. Do not include credentials, state files, personal information or private dashboard exports.
4. Run the [unit tests](README.md#test-and-deploy) and `docker compose config --quiet`. For changes to processing, repeat the [outage drill](README.md#reproduce-the-incident-with-docker-compose) in an isolated environment. Document any tests you skipped and why.
5. Open a pull request describing the problem, changes, evidence and rollback. For UI changes, include a redacted screenshot. For dependencies, include the source, license and rationale.

Submit only material you have the right to contribute. Unless clearly identified as separately licensed third-party material, contributions are submitted under the repository's MIT license. Preserve existing notices. Maintainers review changes for scope, reproducibility, security and test coverage before merging.
