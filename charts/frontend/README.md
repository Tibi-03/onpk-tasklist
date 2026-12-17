# TaskList frontend chart

The chart deploys the TaskList web UI and a Service named `frontend`.
The frontend proxies API requests to the backend Service in the same namespace.

| Value | Purpose |
| --- | --- |
| `replicaCount` | Desired number of frontend pods. |
| `image.repository`, `image.tag` | Frontend image and tag. |
| `appVersion` | Value exposed by the UI and `/version`. |
| `backendUrl` | Backend URL. The default points to `http://tasklist-backend:8080`. |
| `service.type`, `service.port` | Service type and port. The local configuration uses ClusterIP on port 80. |
| `service.nodePort` | Optional fixed NodePort. The EC2 deployment sets it to match the instance security group and Minikube port mapping. |
| `resources.requests`, `resources.limits` | CPU and memory settings for the container. |

For local testing, use the port-forward printed in the Helm release notes.
Open the forwarded URL in a browser or request `/version`. Request
`/api/info` to check the backend through the frontend proxy.
Both frontend probes use `/healthz`.
