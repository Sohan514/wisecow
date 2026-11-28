# Wisecow - Kubernetes CI/CD Project

Wisecow is a simple Bash-based web application that displays a random fortune using `fortune` and `cowsay`. The app is containerized using Docker and deployed on Minikube. GitHub Actions builds and pushes the Docker image to GHCR, and Argo CD automatically deploys the updated image. Traefik is used for HTTPS access.

## Project structure

```text
wisecow/
├── .github/
│   └── workflows/
│       └── ci-cd.yaml
├── argocd/
│   └── application.yaml
├── k8s/
│   ├── deployment.yaml
│   ├── service.yaml
│   └── ingress.yaml
├── .gitignore
├── Dockerfile
├── wisecow.sh
├── LICENSE
└── README.md
```

- `wisecow.sh` - application script.
- `Dockerfile` - installs dependencies and builds the application image.
- `deployment.yaml` - runs two replicas of Wisecow on port 4499.
- `service.yaml` - exposes the pods through a ClusterIP service on port 80.
- `ingress.yaml` - routes HTTPS requests to the service using Traefik.
- `ci-cd.yaml` - builds, tests and pushes the image, then updates the deployment manifest.
- `application.yaml` - connects Argo CD to the GitHub repository.

## Project flow

```text
Git push -> GitHub Actions -> Build and test -> Push image to GHCR
           -> Update deployment.yaml in Git -> Argo CD -> Minikube

Client -> HTTPS (Traefik) -> Kubernetes Service -> Wisecow Pods
```

## Prerequisites

- Git and Docker
- Minikube v1.39.0 or higher (Docker driver)
- kubectl, curl and OpenSSL
- GitHub account with access to GitHub Actions and GHCR

This project was set up using GitHub Codespaces. KIND is not required.

## 1. Clone the repository

```bash
git clone https://github.com/Sohan514/wisecow.git
cd wisecow
```

If using Codespaces, open the repository in Codespaces instead of cloning it again. Run the following commands from the project directory.

## 2. Build and run the Docker image

```bash
docker build -t wisecow:latest .
docker run --rm wisecow:latest /usr/games/fortune
docker run --rm -p 4499:4499 wisecow:latest
```

Open another terminal and test the application:

```bash
curl http://localhost:4499
```

In Codespaces, open port 4499 from the Ports tab to view the app in the browser. Stop the Docker container using `Ctrl+C` after testing.

## 3. Start Minikube

```bash
minikube start --driver=docker
minikube status
kubectl get nodes
```

For an initial local Kubernetes test, load the image and temporarily use it instead of the registry image:

```bash
minikube image load wisecow:latest
sed -e 's|image: .*|image: wisecow:latest|' \
    -e 's|imagePullPolicy: .*|imagePullPolicy: IfNotPresent|' \
    k8s/deployment.yaml | kubectl apply -f -
kubectl apply -f k8s/service.yaml
kubectl rollout status deployment/wisecow
kubectl get pods
```

The deployment should have two running pods. The command above does not modify the deployment file in Git.

To access the service:

```bash
kubectl port-forward svc/wisecow 8080:80 --address=0.0.0.0
```

In another terminal:

```bash
curl http://localhost:8080
```

For browser access in Codespaces, open forwarded port 8080.

## 4. Configure GitHub Actions and GHCR

The workflow is located at `.github/workflows/ci-cd.yaml`. It runs on pushes to `main` and performs the following steps:

1. Build the Docker image.
2. Test the `fortune` command inside the image.
3. Log in to GHCR using `GITHUB_TOKEN`.
4. Push the image with the `latest` and commit SHA tags.
5. Update the image tag in `k8s/deployment.yaml` and push the manifest back to GitHub.

The workflow needs `contents: write` and `packages: write` permissions. The repository must allow the workflow to push its manifest commit to `main`.

After a successful workflow run, open the `wisecow` package on GitHub and set its visibility to Public. A public repository does not automatically make its container package public.

Test the published image:

```bash
docker pull ghcr.io/sohan514/wisecow:latest
docker run --rm ghcr.io/sohan514/wisecow:latest /usr/games/fortune
```

The deployment manifest should now refer to a GHCR image with a commit SHA tag. Pull the latest manifest and deploy it:

```bash
git pull --ff-only origin main
kubectl apply -f k8s/deployment.yaml
kubectl rollout status deployment/wisecow
```

## 5. Configure Traefik and TLS

Enable the Traefik addon:

```bash
minikube addons enable traefik
kubectl get pods -n kube-system
kubectl get ingressclass
```

Generate a self-signed certificate for `wisecow.local`:

```bash
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout tls.key -out tls.crt \
  -subj "/CN=wisecow.local" \
  -addext "subjectAltName=DNS:wisecow.local"
```

Create the TLS secret in the same namespace as Wisecow:

```bash
kubectl create secret tls wisecow-tls \
  --cert=tls.crt --key=tls.key
```

Make sure `tls.key` and `tls.crt` are ignored by Git. Never commit the private key.

The Ingress manifest uses `ingressClassName: traefik`, the `websecure` entry point, the hostname `wisecow.local` and the `wisecow-tls` secret. It forwards traffic to the Wisecow service on port 80.

```bash
kubectl apply -f k8s/ingress.yaml
kubectl get ingress
```

Run the following in a separate terminal and keep it running to assign an external IP to the Traefik LoadBalancer:

```bash
minikube tunnel
```

Test HTTPS with certificate verification:

```bash
curl --cacert tls.crt \
  --resolve wisecow.local:443:$(minikube ip) \
  https://wisecow.local/
```

If the Minikube IP is not reachable, forward the Traefik service instead:

```bash
kubectl port-forward -n kube-system svc/traefik 8443:443
```

In another terminal:

```bash
curl --cacert tls.crt \
  --resolve wisecow.local:8443:127.0.0.1 \
  https://wisecow.local:8443/
```

## 6. Install and configure Argo CD

```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl wait --for=condition=Ready pod --all -n argocd --timeout=300s
```

Apply the Argo CD application manifest:

```bash
kubectl apply -f argocd/application.yaml
kubectl get applications -n argocd
```

Argo CD monitors the `k8s` directory on the `main` branch and automatically synchronizes the deployment, service and ingress manifests. Automatic sync, pruning and self-healing are enabled.

To open the Argo CD dashboard, run:

```bash
kubectl port-forward svc/argocd-server -n argocd 9090:443 --address=0.0.0.0
```

Open port 9090 in the Codespaces Ports tab, set the protocol to HTTPS and keep the port private. The username is `admin`. Get the initial password in another terminal:

```bash
kubectl get secret argocd-initial-admin-secret -n argocd \
  -o jsonpath='{.data.password}' | base64 -d; echo
```

If the UI does not load through the Codespaces proxy, the dashboard can still be managed using kubectl. Do not expose the dashboard publicly.

The Wisecow application should show `Synced` and `Healthy`. If the Ingress address is empty even after starting the tunnel, check that Traefik has the following container argument configured:

```text
--providers.kubernetesingress.ingressendpoint.publishedservice=kube-system/traefik
```

## 7. Test the complete CI/CD pipeline

First, pull any changes committed by GitHub Actions:

```bash
git pull --ff-only origin main
kubectl get deployment wisecow -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
```

Make a small change to the application, commit it and push it to GitHub:

```bash
printf '\n# CI/CD test\n' >> wisecow.sh
git add wisecow.sh
git commit -m "Test CI/CD pipeline"
git push origin main
```

Check the Actions tab for the successful workflow run. Argo CD will detect the manifest update and roll out new pods without manually applying the deployment.

```bash
git pull --ff-only origin main
kubectl get applications -n argocd
kubectl get pods
kubectl get deployments
kubectl get ingress
kubectl get deployment wisecow -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
```

The deployed image tag should match the updated tag in Git. Test HTTPS again:

```bash
curl --cacert tls.crt \
  --resolve wisecow.local:443:$(minikube ip) \
  https://wisecow.local/
```

The expected result is two running pods, Argo CD showing `Synced` and `Healthy`, and the cow displaying a random fortune over HTTPS.

## Notes

- In Codespaces, `localhost` refers to the remote environment when used from its terminal. Use forwarded ports to access services from your browser.
- TLS is terminated at Traefik. Traffic from Traefik to the Wisecow pods uses HTTP. The certificate is self-signed and is used for local testing.
- Minikube and Argo CD are not always-on services in Codespaces. The Codespace and cluster must be running for deployment and access.
