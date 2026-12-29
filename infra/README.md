# Infraestrutura como Código (Terraform) — SIAES (Fase 2)

Este diretório contém os scripts **Terraform (`>= 1.10.0`)** responsáveis por provisionar toda a infraestrutura em nuvem **AWS (`us-east-1`)** do **SIAES**: rede isolada (VPC), cluster Kubernetes (**Amazon EKS**), banco de dados gerenciado (**Amazon RDS PostgreSQL 16**), repositório de imagens (**Amazon ECR**) e add-ons Kubernetes (**Metrics Server** e **NGINX Ingress Controller**).

---

## 1. Estrutura de Arquivos

```text
infra/
├── bootstrap/                    # Executado 1x: cria S3 Remote State + GitHub OIDC Role
│   ├── versions.tf
│   ├── variables.tf
│   ├── main.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
├── versions.tf                   # Versões mínimas do Terraform e providers
├── backend.tf                    # Backend S3 criptografado com lock nativo (use_lockfile = true)
├── backend.hcl.example           # Modelo de configuração parcial do backend S3
├── locals.tf                     # Padronização de nomes e tags comuns
├── variables.tf                  # Parâmetros de rede, EKS, RDS e charts Helm
├── providers.tf                  # Providers AWS, Kubernetes e Helm (exec aws eks get-token)
├── vpc.tf                        # VPC 2 AZs, subnets públicas/privadas/banco e 1 NAT GW
├── ecr.tf                        # Repositório ECR + lifecycle policy (10 imagens)
├── eks.tf                        # Cluster Amazon EKS + Managed Node Group + Access Entries
├── rds.tf                        # RDS PostgreSQL 16 privado + Security Group restrito ao EKS
├── k8s-addons.tf                 # Helm releases: metrics-server e ingress-nginx (AWS NLB)
├── outputs.tf                    # Outputs úteis (EKS, ECR, RDS e comandos kubectl)
└── terraform.tfvars.example      # Exemplo de variáveis do stack principal
```

---

## 2. Arquitetura Provisionada

```mermaid
flowchart TB
    Internet["Internet / Insomnia / k6"] --> NLB["AWS NLB (Internet-Facing)"]
    subgraph VPC["VPC 10.0.0.0/16 — us-east-1 (2 AZs)"]
        subgraph Pub["Subnets Públicas (10.0.1.0/24, 10.0.2.0/24)"]
            NLB
            NAT["NAT Gateway (1x)"]
        end
        subgraph Priv["Subnets Privadas (10.0.11.0/24, 10.0.12.0/24)"]
            EKS["Amazon EKS v1.31<br/>Managed Node Group: 1..2x t3.medium"]
            NGINX["NGINX Ingress Controller (Helm)"]
            MS["Metrics Server (Helm)"]
        end
        subgraph DBSub["Subnets Banco (10.0.21.0/24, 10.0.22.0/24)"]
            RDS[("RDS PostgreSQL 16.4<br/>db.t4g.micro (Privado, SSL)")]
        end
    end
    ECR["Amazon ECR (siaes-api)"] -. "Image Pull" .-> EKS
    NLB --> NGINX
    NGINX --> EKS
    EKS -->|"TCP 5432 (SG restrito)"| RDS
    EKS -->|"HTTPS via NAT"| Resend["Resend Email API"]
```

---

## 3. Decisões Arquiteturais e Justificativas (Por que esta arquitetura?)

Esta seção registra o racional técnico e os *trade-offs* por trás de cada escolha de infraestrutura da Fase 2 — unindo boas práticas de produção com controle consciente de custos (**FinOps**) para um ambiente acadêmico de estudos.

| Decisão | Por que escolhemos esta abordagem | Alternativa considerada / Trade-off |
| :--- | :--- | :--- |
| **AWS (`EKS + RDS + ECR`)** | Entrega um ambiente real de nuvem com orquestração gerenciada, registry privado e banco de dados gerenciado, permitindo validar o ciclo completo de IaC e CI/CD via GitHub Actions. | Cluster local (`Kind`/`Minikube`) teria custo zero, mas não validaria provisionamento real de rede, IAM, Load Balancer e deploy contínuo em nuvem. |
| **Amazon EKS + Managed Node Group privado + Access Entries** | A AWS gerencia o control plane, patches do SO dos nodes e escalonamento horizontal de máquinas. O uso de *EKS Access Entries* substitui o legado `aws-auth` ConfigMap por IAM nativo e auditável. | Nodes *self-managed* exigem manutenção manual; Fargate adiciona complexidade em add-ons e limita flexibilidade de daemonsets/métricas. |
| **Amazon RDS PostgreSQL 16 privado com SSL forçado** | Separa camada *stateless* (API no Kubernetes) da camada *stateful* (dados), garantindo backups automáticos, criptografia em repouso, `rds.force_ssl = 1` e Security Group aceitando TCP `5432` **apenas** dos worker nodes EKS (alinhado à [ADR 001](../docs/adrs/adr-001-escolha-do-banco-de-dados.md)). | Banco em pod Kubernetes (`StatefulSet` + PVC) reduziria custo em ~US\$ 0,02/h, porém acoplaria persistência e manutenção ao ciclo de vida do cluster. |
| **VPC em 2 AZs + 1 NAT Gateway + 1–2 nodes `t3.medium`** | Isola workloads e banco em subnets privadas com saída controlada à internet (para API Resend e pull de imagens). Optou-se por **1 NAT Gateway** e **1 node inicial (`max 2`)** para reduzir custos em ~50% durante estudos e testes, mantendo a topologia pronta para escalar. | Em produção crítica, usaria-se 1 NAT Gateway por AZ, `min 2` nodes em AZs distintas e RDS Multi-AZ — basta ajustar variáveis em [`variables.tf`](variables.tf). |
| **Módulos oficiais (`terraform-aws-modules`) + separação `/infra/bootstrap`** | Reutiliza módulos amplamente testados pela comunidade para VPC, EKS e RDS (menos código propenso a erro e aderente a boas práticas AWS). Separar `/bootstrap` evita o dilema "ovo e galinha" do backend remoto S3 e do provedor OIDC. | Escrever dezenas de recursos crus em HCL aumentaria a verbosidade sem ganho funcional para o objetivo da fase. |
| **Backend S3 com `use_lockfile = true` (Terraform ≥ 1.10)** | Habilita *remote state* compartilhado, versionado e criptografado com *state locking* nativo via *conditional writes* (`.tflock`) diretamente no S3. | Elimina a necessidade de provisionar e manter uma tabela DynamoDB extra apenas para lock do Terraform. |
| **GitHub Actions OIDC (sem chaves estáticas)** | O GitHub troca um JWT efêmero por credenciais temporárias da AWS via `sts:AssumeRoleWithWebIdentity`, com Trust Policy restrita ao repositório autorizado. | Evita armazenar `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY` de longa duração em Secrets do GitHub, reduzindo drasticamente a superfície de ataque. |
| **NGINX Ingress Controller (Helm) sobre AWS NLB** | Fornece camada L7 agnóstica de nuvem (`ingressClassName: nginx`), permitindo migrar os manifestos de `/k8s` para GKE/AKS/Kind com impacto mínimo, além de concentrar roteamento em um único AWS NLB. | Um `Service type: LoadBalancer` por API geraria múltiplos NLBs (custo maior); o AWS Load Balancer Controller (ALB) traria maior acoplamento à AWS e exigiria mais IAM/CRDs. |
| **`metrics-server` com `--metric-resolution=15s`** | Reduz o intervalo de coleta de métricas de CPU/Memória para que o HPA reaja rapidamente durante picos reais e na demonstração em vídeo. | O intervalo padrão (`60s`) atrasaria a percepção de escala em testes curtos de carga. |
| **Governança de custos no `terraform-infra.yml`** | O workflow executa `plan` em Pull Requests, mas exige disparo manual (`workflow_dispatch`) para `apply` e confirmação explícita (`DESTROY`) para `destroy`, com limpeza prévia de Ingress/namespace para evitar NLBs/ENIs órfãs. | Executar `apply` automático em todo push na `main` manteria recursos pagos ativos involuntariamente após cada commit. |

> **Nota sobre custo × segurança**: `skip_final_snapshot = true`, `deletion_protection = false` e `force_delete = true` no ECR foram adotados intencionalmente para permitir `terraform destroy` limpo e repetível após testes e gravação do vídeo. Em produção real, esses flags devem ser invertidos.

---

## 4. Inventário de Recursos Criados

### Stack `/infra/bootstrap` (executado 1 única vez)

| Recurso | Finalidade |
| :--- | :--- |
| `aws_s3_bucket.terraform_state` | Armazena o `terraform.tfstate` remoto e arquivos `.tflock` (com versionamento, criptografia AES-256 e bloqueio de acesso público). |
| `aws_iam_openid_connect_provider.github` | Integração federada com `token.actions.githubusercontent.com` (elimina chaves estáticas `AWS_ACCESS_KEY_ID`). |
| `aws_iam_role.github_actions_deploy` | Role assumida pelos workflows do GitHub Actions do repositório autorizado (`var.github_repository`). |
| `aws_iam_role_policy.*` | Permissões para leitura/escrita/exclusão no bucket de state (incluindo `.tflock`) e provisionamento/deploy AWS. |

### Stack principal `/infra`

| Recurso | Especificação Padrão | Finalidade |
| :--- | :--- | :--- |
| `module.vpc` (`terraform-aws-modules/vpc/aws`) | `10.0.0.0/16`, 2 AZs, 1 NAT GW | Rede dedicada com tags `kubernetes.io/role/elb` e `internal-elb` para discovery automático do NLB. |
| `aws_ecr_repository.siaes_api` | AES-256, `scan_on_push`, `force_delete` | Repositório de imagens Docker da API com lifecycle policy mantendo as últimas 10 imagens. |
| `module.eks` (`terraform-aws-modules/eks/aws`) | K8s `1.31`, `t3.medium` (min 1, desired 1, max 2) | Cluster gerenciado em subnets privadas com Access Entries e addons `coredns`, `kube-proxy`, `vpc-cni`. |
| `aws_security_group.rds` | Ingress TCP `5432` apenas do SG dos nodes EKS | Isola completamente o banco de dados dentro da VPC. |
| `module.rds` (`terraform-aws-modules/rds/aws`) | PostgreSQL `16.4`, `db.t4g.micro`, 20 GB GP3/auto-scale até 50 GB | Banco gerenciado privado, criptografado e com `rds.force_ssl = 1`. |
| `helm_release.metrics_server` | Chart `3.12.2`, `--metric-resolution=15s` | Habilita métricas de CPU/Memória para o HPA (`autoscaling/v2`). |
| `helm_release.ingress_nginx` | Chart `4.12.0`, 1 réplica, AWS NLB internet-facing | Ingress Controller agnóstico de cloud para rotear tráfego HTTP para o `Service` `siaes-api-svc`. |

> **Observação sobre State Locking**: Este projeto utiliza Terraform `>= 1.10.0` com `use_lockfile = true` no backend S3 (locking nativo via conditional writes `.tflock`), dispensando tabela DynamoDB separada.

---

## 5. Estimativa de Custos AWS (`us-east-1`)

Valores aproximados **com toda a infraestrutura ativa**:

| Serviço | Estimativa / hora | Estimativa / dia (24h) |
| :--- | :--- | :--- |
| Amazon EKS Control Plane | ~US\$ 0,10 | ~US\$ 2,40 |
| 1x EC2 `t3.medium` (worker node) | ~US\$ 0,042 | ~US\$ 1,00 |
| NAT Gateway (1x) | ~US\$ 0,045 | ~US\$ 1,08 |
| AWS NLB (ingress-nginx) | ~US\$ 0,023 | ~US\$ 0,55 |
| RDS PostgreSQL `db.t4g.micro` (20 GB) | ~US\$ 0,020 | ~US\$ 0,48 |
| **Total aproximado** | **~US\$ 0,23 / hora** | **~US\$ 5,51 / dia** |

---

## 6. Pré-requisitos

- **AWS CLI v2** autenticado (`aws configure` e `aws sts get-caller-identity`).
- **Terraform >= 1.10.0** (ou uso via container `hashicorp/terraform:1.10.5`).
- **kubectl** e **Helm** (para inspeção local do cluster após o `apply`).
- Conta AWS padrão com permissão para criar IAM Roles, OIDC, VPC, EKS, RDS, ECR e S3.

---

## 7. Passo a Passo de Provisionamento

### Passo 1 — Executar o Bootstrap (1 única vez)

```bash
cd infra/bootstrap
cp terraform.tfvars.example terraform.tfvars
```

Edite `terraform.tfvars` definindo um `state_bucket_name` globalmente único (ex.: `siaes-tfstate-<SEU_ACCOUNT_ID>-us-east-1`) e confirme `github_repository`. Se a conta já possuir o provedor OIDC do GitHub, altere `create_oidc_provider = false`.

```bash
terraform init
terraform plan
terraform apply
```

Anote os outputs:

- `tf_state_bucket_name`
- `github_actions_role_arn`

### Passo 2 — Configurar Variables e Secrets no GitHub

No repositório (`Settings → Secrets and variables → Actions`):

- **Variables**:
  - `AWS_REGION`: `us-east-1`
  - `TF_STATE_BUCKET`: `<valor de tf_state_bucket_name>`
  - `TF_STATE_KEY`: `siaes/prod/terraform.tfstate`
  - `EKS_CLUSTER_NAME`: `siaes-prod-eks`
  - `ECR_REPOSITORY`: `siaes-api`
  - `RDS_INSTANCE_IDENTIFIER`: `siaes-prod-postgres`
  - `DB_NAME`: `siaes_db`
  - `DB_USERNAME`: `siaes_user`
  - `RESEND_FROM_EMAIL`: `onboarding@resend.dev`
- **Secrets**:
  - `AWS_ROLE_ARN`: `<valor de github_actions_role_arn>`
  - `DB_MASTER_PASSWORD`: senha forte do PostgreSQL (sem `; = ' " @ / \`)
  - `JWT_SECRET`: chave aleatória com no mínimo 32 caracteres
  - `RESEND_API_TOKEN`: token real da API Resend
  - `LGPD_ENCRYPTION_KEY`: chave de criptografia AES-256 para dados sensíveis (mínimo 32 caracteres)
  - `SONAR_TOKEN`: token do SonarCloud (usado no `ci.yml`)

### Passo 3 — Aplicar o Stack Principal (`/infra`)

**Opção A (Recomendada — via GitHub Actions):**

1. Acesse a aba **Actions → Terraform Infrastructure (AWS)**.
2. Clique em **Run workflow**.
3. Escolha `action = plan` para revisar ou `action = apply` para provisionar tudo na AWS.

**Opção B (Local via terminal):**

```bash
cd infra
cp backend.hcl.example backend.hcl
cp terraform.tfvars.example terraform.tfvars
# Edite backend.hcl com seu bucket e terraform.tfvars com seu DB password / admin ARN
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

### Passo 4 — Conectar o `kubectl` ao Cluster EKS

```bash
aws eks update-kubeconfig --region us-east-1 --name siaes-prod-eks
kubectl get nodes
kubectl get pods -n ingress-nginx
kubectl get pods -n kube-system -l app.kubernetes.io/name=metrics-server
```

---

## 8. Destruição Segura (`terraform destroy`)

> [!WARNING]
> **Sempre remova os recursos Kubernetes/Ingress antes de destruir o Terraform.** Isso evita que o AWS NLB e suas ENIs fiquem órfãos bloqueando a exclusão da VPC.

**Via GitHub Actions (já executa a limpeza prévia automaticamente):**

1. Acesse **Actions → Terraform Infrastructure (AWS) → Run workflow**.
2. Selecione `action = destroy`.
3. Digite exatamente `DESTROY` em `confirm_destroy`.

**Via terminal local:**

```bash
# 1. Limpar recursos do namespace siaes
kubectl delete ingress --all -n siaes --ignore-not-found=true
kubectl delete -f ../k8s/service.yaml -f ../k8s/deployment.yaml -f ../k8s/hpa.yaml -f ../k8s/migration-job.yaml -f ../k8s/namespace.yaml --ignore-not-found=true
sleep 15

# 2. Destruir infraestrutura Terraform
terraform -chdir=infra destroy
```

> O bucket S3 criado em `/infra/bootstrap` possui `prevent_destroy = true` para proteger o histórico do state contra exclusão acidental.
