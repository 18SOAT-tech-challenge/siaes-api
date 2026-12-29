# Manifestos Kubernetes (`/k8s`) — SIAES (Fase 2)

Este diretório contém todos os manifestos declarativos para executar a **SIAES API (.NET 10)** em um cluster **Amazon EKS** com alta disponibilidade, migrations seguras via `Job`, exposição via **NGINX Ingress Controller** e escalabilidade horizontal automática (**HPA**).

---

## 1. Visão Geral dos Manifestos

| Arquivo | Recurso K8s | Responsabilidade |
| :--- | :--- | :--- |
| [`namespace.yaml`](namespace.yaml) | `Namespace/siaes` | Isola todos os workloads e configurações do SIAES. |
| [`configmap.yaml`](configmap.yaml) | `ConfigMap/siaes-api-config` | Configurações não-sensíveis (`Production`, `Swagger__Enabled=true`, `HttpsRedirection__Enabled=false`, JWT Issuer/Audience, Resend FromEmail). |
| [`secret.yaml`](secret.yaml) | `Secret/siaes-api-secret` | **Template seguro** com placeholders (`REPLACE_WITH_*`). Nunca commite credenciais reais neste arquivo! |
| [`migration-job.yaml`](migration-job.yaml) | `Job/siaes-db-migration` | Executa `dotnet SIAES.API.dll --migrate-only` de forma isolada antes do rollout dos pods, evitando *race conditions* com HPA. |
| [`deployment.yaml`](deployment.yaml) | `Deployment/siaes-api` | 1 réplica inicial, `RollingUpdate` (`maxUnavailable: 0`), `runAsNonRoot: true`, `topologySpreadConstraints`, requests `100m/128Mi`, limits `250m/256Mi` e probes `/health/live` + `/health/ready`. |
| [`service.yaml`](service.yaml) | `Service/siaes-api-svc` | Serviço interno `ClusterIP` roteando `:80 → :8080`. |
| [`ingress.yaml`](ingress.yaml) | `Ingress/siaes-api-ingress` | Roteamento HTTP via `ingressClassName: nginx` conectado ao AWS NLB criado pelo Terraform. |
| [`hpa.yaml`](hpa.yaml) | `HorizontalPodAutoscaler/siaes-api-hpa` | Escala de **1 a 4 réplicas** quando CPU > **70%** ou Memória > **80%**. |

---

## 2. Pré-requisitos

- Cluster EKS provisionado via [`/infra`](../infra/README.md) (com `metrics-server` e `ingress-nginx` ativos).
- Imagem publicada no **Amazon ECR**.
- `kubectl` apontando para o cluster:
  ```bash
  aws eks update-kubeconfig --region us-east-1 --name siaes-prod-eks
  ```

---

## 3. Deploy Manual Passo a Passo

> No fluxo automatizado, todas as etapas abaixo são executadas pelo workflow [`.github/workflows/cd-deploy.yml`](../.github/workflows/cd-deploy.yml).

### 3.1. Namespace e ConfigMap
```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml
```

### 3.2. Criação do Secret (sem gravar credenciais no Git)
Obtenha o hostname do RDS e gere o Secret diretamente via CLI:
```bash
RDS_HOST=$(aws rds describe-db-instances \
  --db-instance-identifier siaes-prod-postgres \
  --query "DBInstances[0].Endpoint.Address" \
  --output text)

kubectl create secret generic siaes-api-secret \
  --namespace siaes \
  --from-literal="ConnectionStrings__DefaultConnection=Host=${RDS_HOST};Port=5432;Database=siaes_db;Username=siaes_user;Password=<DB_PASSWORD>;SSL Mode=Require;Trust Server Certificate=true" \
  --from-literal="JwtSettings__Secret=<JWT_SECRET_MIN_32_CHARS>" \
  --from-literal="ResendSettings__ApiToken=<RESEND_API_TOKEN>" \
  --from-literal="EncryptionSettings__Key=<LGPD_ENCRYPTION_KEY>" \
  --dry-run=client -o yaml | kubectl apply -f -
```

### 3.3. Executar Migrations do EF Core (Job)
```bash
IMAGE_URI="<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/siaes-api:latest"

kubectl delete job siaes-db-migration -n siaes --ignore-not-found=true
sed "s|REPLACE_WITH_ECR_IMAGE_URI|${IMAGE_URI}|g" k8s/migration-job.yaml | kubectl apply -f -
kubectl wait --for=condition=complete job/siaes-db-migration -n siaes --timeout=180s
```

### 3.4. Aplicar Deployment, Service, Ingress e HPA
```bash
sed "s|REPLACE_WITH_ECR_IMAGE_URI|${IMAGE_URI}|g" k8s/deployment.yaml | kubectl apply -f -
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/ingress.yaml
kubectl apply -f k8s/hpa.yaml
kubectl rollout status deployment/siaes-api -n siaes --timeout=180s
```

### 3.5. Obter URL Pública da API (AWS NLB)
```bash
NLB_DNS=$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "API:     http://${NLB_DNS}"
echo "Swagger: http://${NLB_DNS}/swagger"
echo "Live:    http://${NLB_DNS}/health/live"
echo "Ready:   http://${NLB_DNS}/health/ready"
```

---

## 4. Demonstração e Teste de Escalabilidade Automática (HPA)

1. **Em um terminal**, acompanhe o HPA e os pods em tempo real:
   ```bash
   kubectl get hpa -n siaes -w
   ```
2. **Em outro terminal**, acompanhe o consumo de CPU/Memória:
   ```bash
   kubectl top pods -n siaes
   ```
3. **Em um terceiro terminal**, dispare o teste de carga **k6** ([`scripts/load-test/hpa-stress-test.js`](../scripts/load-test/hpa-stress-test.js)):
   ```bash
   # Usando k6 instalado localmente:
   k6 run -e BASE_URL="http://${NLB_DNS}" scripts/load-test/hpa-stress-test.js

   # Ou sem instalar k6 (via Docker):
   docker run --rm -i -e BASE_URL="http://${NLB_DNS}" grafana/k6 run - < scripts/load-test/hpa-stress-test.js
   ```
4. Observe a CPU ultrapassar **70%** (sobre `100m` de request) e o HPA escalar automaticamente de **1** para **2 → 4 réplicas**, retornando a **1** após o término da janela de estabilização (120s).

---

## 5. Troubleshooting Rápido

```bash
# Logs da aplicação
kubectl logs -n siaes -l app.kubernetes.io/name=siaes-api --tail=100 -f

# Logs do Job de migration
kubectl logs -n siaes -l app.kubernetes.io/name=siaes-db-migration --tail=100

# Eventos de erro / probes / scheduling
kubectl describe pod -n siaes -l app.kubernetes.io/name=siaes-api
kubectl describe hpa -n siaes siaes-api-hpa
```
