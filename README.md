# TaskList

A three tier task list. Add a task, tick it off, delete it. That is the whole
application.

Your job is not to change it. Your job is to package it, deploy it, and ship it.

## ONPK submission overview

| Part | Verified result |
| --- | --- |
| [Docker](#onpk-implementation-docker) | Both `1.0.4` images are published on Docker Hub. The README records the non-root checks and the image-size comparison before and after `.dockerignore`. |
| [Helm](#onpk-implementation-helm) | Three charts ran together on Minikube. Requests over separate connections reached all three backend replicas. Each chart has a values schema, resource settings, and probes. |
| [CI/CD](#verified-rollout) | Pushing `v1.0.4` triggered GitHub Actions. Flux reconciled the Helm releases, and both endpoints reported the new version. |
| [AWS](terraform/README.md#recorded-verification) | Terraform deployed `dev` to EC2 with Minikube in `eu-north-1`. The lab used S3 state locking and automatic bootstrap through `user_data`. Both private ECR images were deployed and the backend reported `databaseConnected: true`. |

The recorded AWS verification includes the successful ECR workflow, the
rollout results, and the task create, complete, and delete test. The EC2
demo restricted inbound SSH and application traffic to the operator's IPv4
address. The AWS guide explains how to reproduce the demo with your own IP.

`prod` is provided as a separate Terraform configuration. [EKS](terraform/README.md#optional-eks-configuration)
is a draft that reached the planning stage. The verified AWS deployment ran
on EC2 with Minikube.

## The three tiers

```
  browser  ->  frontend :3000  ->  backend :8080  ->  mongodb :27017
               Node + Express      Node + Express     stock image
               serves the UI       REST API           stores the todos
               proxies /api
```

| Folder | What it is |
|---|---|
| `frontend/` | The web UI and its server |
| `backend/` | The REST API |
| none | MongoDB, use the official `mongo` image as it is |

MongoDB needs nothing built. It creates its collection on the first write.

Each folder has a `README.md` listing its port and its environment variables.
That is all you need.

## Environment variables you will need

| Tier | Variable | Example |
|---|---|---|
| frontend | `BACKEND_URL` | `http://backend:8080` |
| frontend | `APP_VERSION` | `1.0.0` |
| backend | `MONGO_URL` | `mongodb://root:secret@mongodb:27017/?authSource=admin` |
| backend | `APP_VERSION` | `1.0.0` |
| mongodb | `MONGO_INITDB_ROOT_USERNAME` | `root` |
| mongodb | `MONGO_INITDB_ROOT_PASSWORD` | `secret` |

`MONGO_URL` contains a password. It is not the same kind of thing as
`APP_VERSION`, and it should not be handled the same way.

## Rules

1. Nothing from the tables above may be baked into an image. The same image must
   run anywhere with different values.
2. One image per tier. Two Dockerfiles, since MongoDB is used as published.
3. `latest` is not a version.

## You can check each tier on its own

Neither tier crashes when the thing below it is missing, so you can verify your
images one at a time.

| Tier | Your image is correct when |
|---|---|
| backend | `curl localhost:8080/api/info` returns your `APP_VERSION`, with `databaseConnected: false` |
| frontend | the page loads and the status line says the backend is unreachable |

Both of those are a pass.

## Useful to know

- `APP_VERSION` appears in the page footer. Once you are deploying through a
  pipeline, that is how you prove the running version is the one you built.
- The footer also shows which backend instance answered. When you scale to more
  than one replica, watch it change.

## ONPK implementation: Docker

The frontend and backend use separate Dockerfiles. MongoDB uses the official
`mongo:7` image. This section documents the completed Docker stage.

### Build locally

From the repository root:

```bash
docker build -t frontend:1.0.1 ./frontend
docker build -t backend:1.0.1 ./backend
```

Both images use `node:22`. Each Dockerfile copies `package.json` first and
installs production dependencies with `npm install --omit=dev`. It then copies
`server.js` and, for the frontend, `public/`. This order lets Docker reuse the
dependency layer when only application files change.

### Published images

Both [frontend](https://hub.docker.com/r/tibike179/tasklist-frontend/tags) and
[backend](https://hub.docker.com/r/tibike179/tasklist-backend/tags) have tags
`1.0.0` and `1.0.1` on Docker Hub. Release `1.0.1` adds non-root execution and
a `.dockerignore` to each build context.

```bash
docker pull tibike179/tasklist-frontend:1.0.1
docker pull tibike179/tasklist-backend:1.0.1
```

### Run and verify each component

These commands use the locally built images. To run the published images,
use the full Docker Hub names from the pull commands. Host ports `3002` and
`8082` allow these tests to run alongside containers using `3000` and `8080`.

```bash
docker run --rm -d --name frontend-101-test -p 3002:3000 -e APP_VERSION=1.0.1 frontend:1.0.1
docker run --rm -d --name backend-101-test -p 8082:8080 -e APP_VERSION=1.0.1 backend:1.0.1

curl -fsS http://localhost:3002/version
curl -fsS http://localhost:8082/api/info
```

| Check | Observed result |
| --- | --- |
| Frontend `/version` | `"version":"1.0.1"` |
| Backend `/api/info` | `"version":"1.0.1"`, `"databaseConnected":false` |

Both responses also report the container instance. With the frontend and
backend tested independently, the UI at [localhost:3002](http://localhost:3002)
is expected to report that the backend is unreachable.

```bash
docker stop frontend-101-test backend-101-test
```

### Non-root execution

Each Dockerfile sets `USER node` after installing dependencies. Both checks
returned `uid=1000(node) gid=1000(node)`.

```bash
docker run --rm frontend:1.0.1 id
docker run --rm backend:1.0.1 id
```

### Build context and image size

Each `.dockerignore` excludes local `node_modules/`, `npm-debug.log*` and
`.env`. The table compares the `CONTENT SIZE` column from `docker image ls`.

| Component | Before `.dockerignore` (`before-ignore`) | After `.dockerignore` (`1.0.1`) |
| --- | ---: | ---: |
| Frontend | 412 MB | 412 MB |
| Backend | 417 MB | 417 MB |

The reported sizes were identical at the displayed precision. Both Dockerfiles
already copied only the files and directories needed to run their component.

## ONPK implementation: Helm

The application is installed as three releases in the same namespace.
Each chart documents its values and prints access or verification instructions.

| Chart | Component documentation |
| --- | --- |
| `charts/frontend` | [Frontend chart](charts/frontend/README.md) |
| `charts/backend` | [Backend chart](charts/backend/README.md) |
| `charts/mongodb` | [MongoDB chart](charts/mongodb/README.md) |

### Install on Minikube

From the repository root, use the `onpk` Minikube profile. The MongoDB
chart creates the Secret referenced by the backend release. The frontend
uses ClusterIP locally and exposes the configured Service port through a
port-forward.

```bash
minikube start -p onpk --driver=docker

helm upgrade --install tasklist-mongodb ./charts/mongodb \
  --kube-context onpk -n tasklist --create-namespace --wait --timeout 5m

helm upgrade --install tasklist-backend ./charts/backend \
  --kube-context onpk -n tasklist --wait --timeout 5m \
  --set mongo.secretName=tasklist-mongodb-auth

helm upgrade --install tasklist-frontend ./charts/frontend \
  --kube-context onpk -n tasklist --wait --timeout 5m

kubectl --context onpk -n tasklist port-forward svc/frontend 3003:80
```

Open [localhost:3003](http://localhost:3003) and create, complete and delete a
task. From a second terminal, check the API through the frontend:

```bash
curl -fsS http://localhost:3003/api/info
```

The expected result includes version `1.0.1`, a backend pod name in
`instance` and `databaseConnected: true`.

### Verify backend scaling

```bash
helm upgrade tasklist-backend ./charts/backend \
  --kube-context onpk -n tasklist --wait --timeout 5m \
  --set replicaCount=3 --set mongo.secretName=tasklist-mongodb-auth

kubectl --context onpk -n tasklist get pods -l app=tasklist,tier=backend
kubectl --context onpk -n tasklist get endpointslice \
  -l kubernetes.io/service-name=tasklist-backend
```

The test produced three ready backend pods and three Service endpoints.
Requests sent from the frontend pod to the backend Service over separate TCP
connections reached all three replicas. Each returned version `1.0.1` and
`databaseConnected: true`.

### Chart validation and probes

Each chart defines CPU and memory requests and limits and includes a
`values.schema.json`. To verify validation, lint the defaults and try an
invalid frontend Service type. The final command is expected to fail.

```bash
for chart in frontend backend mongodb; do
  helm lint "./charts/$chart" || break
done

helm template frontend ./charts/frontend --set service.type=NodePor
```

The frontend uses `/healthz` for liveness and readiness. The backend uses
`/healthz` for liveness and `GET /api/todos` for database-aware readiness.
MongoDB uses TCP startup, liveness and readiness probes. MongoDB storage is
ephemeral because the chart uses `emptyDir`.

## ONPK implementation: CI/CD

GitHub Actions uses the existing Dockerfiles and builds both images on a tagged
commit. The smoke tests check the version exposed by each image before pushing
to Docker Hub. Flux runs inside Minikube and reconciles the desired release from
Git. This setup keeps access to the local Kubernetes API inside the cluster.

### Publish a release

Configure the GitHub Actions repository secret `DOCKERHUB_TOKEN` with a
Docker Hub token that can push to both repositories. From a commit containing
the workflow, push an unused release tag in the form `vMAJOR.MINOR.PATCH`.
The verification below used:

```bash
git tag v1.0.4
git push origin v1.0.4
```

The workflow removes the leading `v`, builds and tests both images, then pushes
them with the resulting tag. After both pushes succeed, a separate job updates
`gitops/releases/release.env` on `main`. Flux passes that version to the
`image.tag` and `appVersion` values of both Helm releases. The promotion job
needs permission to push the version commit to `main`.

### Enable CD on the existing Minikube deployment

Push the GitOps files to `main` first. The namespace `tasklist`, MongoDB release
and Secret `tasklist-mongodb-auth` must already exist from the Helm stage.
Bootstrap Flux and register the repository:

```bash
kubectl --context onpk apply --server-side \
  -f https://github.com/fluxcd/flux2/releases/latest/download/install.yaml

kubectl --context onpk -n flux-system wait --for=condition=Available \
  deployment/source-controller deployment/kustomize-controller deployment/helm-controller \
  --timeout=300s

kubectl --context onpk apply -f gitops/sync.yaml
kubectl --context onpk -n tasklist wait --for=condition=Ready \
  kustomization/tasklist --timeout=300s
kubectl --context onpk -n tasklist get gitrepositories,kustomizations,helmreleases
```

Flux uses the existing Helm release names and storage namespace. The backend
stays at three replicas with the same MongoDB Secret. MongoDB remains managed
by its separate Helm release. Keep version changes for the frontend and backend
in Git once Flux manages them.

Flux deploys the version currently recorded in `gitops/releases/release.env`.
Open the frontend port-forward and check both endpoints:

```bash
kubectl --context onpk -n tasklist port-forward svc/frontend 3003:80
```

In another terminal:

```bash
curl -fsS http://localhost:3003/version
curl -fsS http://localhost:3003/api/info
```

Both components should report the version in `gitops/releases/release.env`,
and the backend should report `databaseConnected: true`.

### Verified rollout

The Minikube deployment started at `1.0.3`. Pushing Git tag `v1.0.4` triggered
[GitHub Actions run #3](https://github.com/Tibi-03/onpk-tasklist/actions/runs/49353916914).
Both the publish and promotion jobs succeeded. The workflow published the two
Docker Hub images with tag `1.0.4` and recorded
`VERSION=1.0.4` on `main`. Flux reconciled both Helm releases automatically.

| Endpoint | Observed result after rollout |
| --- | --- |
| Frontend `/version` | `version: 1.0.4` |
| Backend `/api/info` via the frontend | `version: 1.0.4`, `databaseConnected: true` |

During the rollout, the frontend pod selected by `kubectl port-forward` was
replaced and the local tunnel closed. Running the same port-forward command
again restored access to the frontend on port `3003`.

## ONPK implementation: AWS

TaskList was deployed in `eu-north-1` on EC2 with Minikube. Terraform created
the network and instance, and `user_data` installed the tools and deployed the
three Helm releases. The `dev` and `prod` configurations share modules and
use separate S3 state keys with locking. The demo used `dev`.

[GitHub Actions published both TaskList images to Amazon ECR](https://github.com/Tibi-03/onpk-tasklist/actions/runs/50295547266)
using GitHub OIDC. The EC2 instance used its own IAM role to pull both images.
After the rollout, `/version` and `/api/info` reported `1.0.4`, and the backend
reported `databaseConnected: true`.

See the [AWS deployment guide](terraform/README.md) for the
[recorded verification](terraform/README.md#recorded-verification),
reproduction steps, and cleanup. The EC2 route is the verified cloud deployment.
