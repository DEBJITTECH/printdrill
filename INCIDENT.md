# Incident report | Worker outage

## Local baseline

The Docker Desktop test used a real MongoDB container and simulated printing. The API accepted 20 different ticket IDs per batch while the worker was stopped. Prometheus reported QueueStalled firing in the first trial. Detection was checked after 53 seconds, so exact time to detect is unknown.

| Workers at restart | Waiting before | Added completions | Recovery including startup | Waiting after |
|---|---:|---:|---:|---:|
| 1 | 20 | 20 | 45.32 s | 0 |
| 2 | 20 | 20 | 23.33 s | 0 |

Timing began at the Docker recovery command and ended on the first poll reporting zero waiting. The second run used a shorter pause and recreated workers. The observed 1.94x speedup is one comparison on this laptop, not a capacity guarantee. Final checks found 40 distinct completed IDs in MongoDB, 40 completions through Grafana, no active alerts and one running worker.

## Write your own report

- When did you stop the worker, observe an alert, begin recovery and see the queue clear?
- What could users still do? What failed?
- Which ticket IDs and logs prove recovery?
- Why did HTTP readiness alone miss the failure?
- Repeat each trial three times under equal conditions. Compare median times.
- Attach your own screenshots and PR link. Propose one prevention measure and a test for it.
