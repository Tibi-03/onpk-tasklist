# TaskList MongoDB chart

The chart runs one MongoDB replica using the official `mongo:7` image. The
backend connects through the `tasklist-mongodb` Service in the same namespace.

| Value | Purpose |
| --- | --- |
| `image.repository`, `image.tag` | MongoDB image and tag. |
| `service.type`, `service.port` | Service settings. Use ClusterIP and port 27017 for the project deployment. |
| `auth.secretName` | Secret created by the chart. The default is `tasklist-mongodb-auth`. |
| `resources.requests`, `resources.limits` | CPU and memory settings for the container. |

The Secret contains the initial MongoDB credentials and the `MONGO_URL` key
used by the backend. The chart reuses existing credentials on upgrade. Set
`mongo.secretName` in the backend release to match `auth.secretName`.

The Deployment mounts an `emptyDir` at `/data/db`. Replacing the MongoDB pod
discards its data. Startup, liveness and readiness use TCP probes on the
MongoDB port.
