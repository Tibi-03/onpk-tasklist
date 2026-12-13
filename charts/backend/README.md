# TaskList backend chart

The chart deploys the REST API and a Service named `tasklist-backend`.
The frontend uses its default endpoint, `http://tasklist-backend:8080`, from
the same namespace. The backend sets `INSTANCE_NAME` from the pod name
through the Kubernetes Downward API.

| Value | Purpose |
| --- | --- |
| `replicaCount` | Desired number of backend pods. |
| `image.repository`, `image.tag` | Backend image and tag. |
| `appVersion` | Value exposed by `/api/info`. |
| `service.type`, `service.port` | Service settings. Use ClusterIP and port 8080 for the project deployment. |
| `mongo.database` | Database name. The default is `todos`. |
| `mongo.secretName`, `mongo.secretKey` | Existing Secret and key containing the MongoDB URI. For the integrated deployment, use `tasklist-mongodb-auth` and `MONGO_URL`. |
| `resources.requests`, `resources.limits` | CPU and memory settings for the container. |

Install the MongoDB chart first and supply its Secret name to the backend
release. See the [installation sequence](../../README.md#onpk-implementation-helm).

Liveness calls `/healthz`. Readiness calls `GET /api/todos`, which reads from
MongoDB. An unavailable database therefore affects readiness while the health
endpoint can still report that the process is running. Use the port-forward in
the Helm release notes to inspect `/api/info` directly.
