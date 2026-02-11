# Node-Express EKS Delivery Pipeline

This repository contains a production-grade Node.js Express application integrated with a Jenkins pipeline. The workflow automates everything from local unit testing with Docker to blue/green-style deployments on **Amazon EKS**.

---

## Infrastructure & Kubernetes Architecture

The application is deployed using **Helm** into a Kubernetes cluster, featuring automated scaling and secret management:

* **Deployment (`node-app.yaml`)**: Manages the Node-Express pods with built-in liveness and readiness probes to ensure zero-downtime rolling updates.
* **Horizontal Pod Autoscaler (`app-hpa.yaml`)**: Automatically scales application replicas (Min: 2, Max: 10) based on CPU utilization.
* **External Secrets (`secrets.yaml`)**: Securely synchronizes database passwords and JWT secrets from **AWS Parameter Store** into Kubernetes secrets.
* **Database Config (`configmap.yaml`)**: Dynamically generates the MongoDB connection string using Kubernetes internal DNS.


---

## CI/CD Pipeline Workflow

The `Jenkinsfile` defines a multi-stage pipeline that adapts based on the branch context (Feature vs. Pull Request vs. Master).
Jenkins uses scripts in [shared library files](https://github.com/dragan1979/jenkins-shared-library)

### 1. Continuous Integration (All Branches)
* **Dependency Management**: Securely fetches packages from a Nexus NPM registry.
* **Ephemeral Testing**: Spins up a temporary MongoDB Docker container (`test-db`) to run integration tests in an isolated environment.
* **Code Coverage**: Generates LCOV reports and publishes them directly to the Jenkins UI for instant feedback.
* **Static Analysis**: Integrated with **SonarCloud** to enforce Quality Gates on code smells and security vulnerabilities.

### 2. Pull Request Validation
* **Automated PR Comments**: When a build runs on a Pull Request (`env.CHANGE_ID`), Jenkins automatically posts a summary comment to GitHub. This includes test results, line-coverage percentages, and the Docker image tag.

### 3. Continuous Delivery (Master Branch Only)
* **Approval Gate**: A manual intervention step requires a DevOps engineer to approve the production rollout.
* **ECR Registry**: Authenticates with AWS and pushes the versioned Docker image to **Amazon ECR**.
* **Helm Deployment**: Executes a `helm upgrade --install`, updating the live EKS cluster with the new image tag and environment configurations.

---

## Environment Configuration

| Variable | Description | Source |
| :--- | :--- | :--- |
| `MONGODB_URL` | Connection string for MongoDB | ConfigMap |
| `MONGODB_PASSWORD` | Root password for DB | ExternalSecret (AWS SSM) |
| `JWT_SECRET` | Secret for token signing | ExternalSecret (AWS SSM) |
| `image.tag` | Dynamic versioning | Jenkins Build Number |

---

## How to Trigger
1.  **Feature Branch**: Push code to trigger Tests and Analysis.
2.  **Pull Request**: Open a PR to `master` to trigger the **GitHub PR Comment** logic.
3.  **Merge to Master**: Triggers the **Approval Gate** and final deployment to the **EKS Cluster**.

---
