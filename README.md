# Wisecow on Kubernetes with HTTPS and CI/CD

This project takes the Wisecow app (a small Bash web server that shows a cow saying a random quote), puts it in a Docker container, runs it on Kubernetes with HTTPS, and uses GitHub Actions to build and deploy it automatically.

The original app is from [nyrahul/wisecow](https://github.com/nyrahul/wisecow) (Apache-2.0 license).

## What is in this repo

| File / folder | What it does |
|---|---|
| `wisecow.sh` | The original app |
| `Dockerfile` | Builds the container image |
| `k8s/deployment.yaml` | Runs 2 copies of the app, each with an nginx container for HTTPS |
| `k8s/nginx-configmap.yaml` | nginx settings (HTTPS on port 8443, forwards to the app on 4499) |
| `k8s/service.yaml` | Gives the pods one stable address (port 443) |
| `k8s/kind-config.yaml` | Config for the local test cluster |
| `.github/workflows/ci-cd.yaml` | The CI/CD pipeline |
| `scripts/system_health_monitor.sh` | Problem 2: checks CPU, memory, disk and processes |
| `scripts/app_health_checker.sh` | Problem 2: checks if a website is UP or DOWN |

## How it works

1. The **Dockerfile** installs `fortune`, `cowsay` and `netcat`, copies the script in and starts it on port 4499.
2. Kubernetes runs 2 pods. Each pod has the cow container and an nginx container. nginx uses a TLS certificate stored in a Kubernetes Secret, accepts HTTPS on port 8443, and passes the request to the cow on `localhost:4499`.
3. The **Service** exposes the pods on port 443.
4. On every push to `main`, the **GitHub Actions** pipeline:
   - builds the image and pushes it to `ghcr.io/ananya884/wisecow`
   - creates a temporary Kubernetes cluster (kind), deploys the new image, and checks the app over HTTPS. The pipeline fails if the check fails.

## Run it on your own computer

You need Docker Desktop, kubectl and kind.

```powershell
# 1. Build the image
docker build -t wisecow:local .
docker tag wisecow:local ghcr.io/ananya884/wisecow:latest

# 2. Create a local cluster and load the image
kind create cluster --name wisecow --config k8s/kind-config.yaml
kind load docker-image ghcr.io/ananya884/wisecow:latest --name wisecow

# 3. Create a self-signed certificate and store it in the cluster
mkdir certs
docker run --rm -v "${PWD}\certs:/certs" alpine/openssl req -x509 -nodes -newkey rsa:2048 -days 365 -keyout /certs/tls.key -out /certs/tls.crt -subj "/CN=wisecow.local" -addext "subjectAltName=DNS:wisecow.local"
kubectl create secret tls wisecow-tls --cert=certs/tls.crt --key=certs/tls.key

# 4. Deploy
kubectl apply -f k8s/nginx-configmap.yaml -f k8s/deployment.yaml -f k8s/service.yaml
kubectl rollout status deployment/wisecow

# 5. Open a tunnel, then visit https://localhost:8443
kubectl port-forward svc/wisecow 8443:443
```

The browser shows "Not secure" because the certificate is self-signed. That is expected for a demo. The `certs` folder is in `.gitignore`, so the private key is never uploaded.

## Problem 2: scripts

Both are written in Bash. They need Linux, so on Windows run them in a container, for example:

```powershell
docker run --rm -v "${PWD}:/work" -w /work debian:bookworm-slim bash -c "apt-get update -qq && apt-get install -y -qq procps curl >/dev/null && bash scripts/system_health_monitor.sh"
docker run --rm -v "${PWD}:/work" -w /work debian:bookworm-slim bash -c "apt-get update -qq && apt-get install -y -qq curl >/dev/null && bash scripts/app_health_checker.sh https://example.com"
```

**System health monitor:** checks CPU, memory, disk and process count against thresholds (default 80%, 80%, 80%, 300). It prints `[OK]` or `[ALERT]` and also writes to a log file. Change a limit with an environment variable, e.g. `MEM_THRESHOLD=70`. It returns exit code 1 if there is any alert.

**Application health checker:** takes one or more URLs. A 2xx or 3xx status is `UP`. A 4xx or 5xx status, or no answer, is `DOWN`. It returns exit code 1 if any URL is down.

## Notes

- The Wisecow app uses a very simple server that handles one connection at a time. It is fine for this task, but a real app would use a proper web server.
- For production, I would use an Ingress or Gateway with cert-manager and a trusted certificate instead of a self-signed one.

## Screenshots

**Docker container running locally**

![docker](screenshots/01-docker-run.png)

**Pods and Service on Kubernetes**

![pods](screenshots/02-kubectl-pods.png)

**App served by Kubernetes**

![k8s](screenshots/03-k8s-cow.png)

**HTTPS (TLS) in the browser**

![https](screenshots/04-https-browser.png)

**HTTPS handshake with curl**

![curl](screenshots/05-https-curl.png)

**CI/CD pipeline passed**

![pipeline](screenshots/06-pipeline-green.png)

**Pipeline test over HTTPS**

![pipeline test](screenshots/07-pipeline-https-test.png)
