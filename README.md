# Gbolahan Campbell · Azure Cloud Security

[![AZ-104](https://img.shields.io/badge/AZ--104-Azure_Administrator_Associate-0078D4?logo=microsoftazure&logoColor=white)](https://learn.microsoft.com/api/credentials/share/en-gb/GbolahanCampbell-3034/2B98767CC77853E5?sharingId=F63B449FC34B1196)
![SC-900](https://img.shields.io/badge/SC--900-Security%2C_Compliance_%26_Identity-0078D4?logo=microsoft&logoColor=white)
![AZ-900](https://img.shields.io/badge/AZ--900-Azure_Fundamentals-0078D4?logo=microsoftazure&logoColor=white)
![SC-500](https://img.shields.io/badge/SC--500-in_progress-lightgrey?logo=microsoft&logoColor=white)
[![LinkedIn](https://img.shields.io/badge/LinkedIn-Connect-0A66C2?logo=linkedin&logoColor=white)](https://www.linkedin.com/in/gbolahan-campbell-88399642b/)

I secure, build and troubleshoot Azure environments. This repo holds **fourteen hands-on projects**, each one independently designed, deployed, broken and fixed in Azure. Each one documents **what I built, the design decisions, what broke and how I fixed it, and what it cost to run.** Every fix is backed by real error text, logs or live state, not guesswork.

---

## For reviewers: a 5-minute tour

| If you want to see… | Open | The 30-second version |
|---|---|---|
| **Secure configuration, compliance, CSPM** | [Guardrails](guardrails/) | Azure Policy rolled out Audit → Deny, DeployIfNotExists with a least-privilege managed identity, Defender for Cloud findings fixed and re-validated |
| **Network security** | [Network Security](network-security/) | Hub-spoke with all egress forced through Azure Firewall; an Application Gateway WAF blocking SQL injection and XSS (403) while normal traffic passes |
| **Workload protection and vulnerability management** | [Vulnerability Management](vulnerability-management/) | Defender for Servers found 225 vulnerable packages; OpenSSL (74 CVEs, 3 Critical) prioritized by CVSS, patched, and verified by an independent re-scan |
| **AI security** | [AI Security](ai-security/) | A Foundry model locked down: guardrails proven to block jailbreaks and a blocklisted term while normal prompts pass, keys disabled (Entra only), public access off, Defender for AI |
| **Vulnerability remediation and control validation** | [DevSecOps](devsecops/) | Checkov IaC scanning in CI; 50 findings triaged (fix / false positive / accepted risk) and validated by re-scan |
| **Detection and response** | [Mini-SOC](mini-soc/) | A live SSH brute-force attack (3,661 attempts) detected with a Sentinel KQL rule and shut down with just-in-time access |
| **Identity security** | [Identity Hardening](identity-hardening/) | Conditional Access (report-only first), PIM, break-glass, Access Reviews, plus a deliberate lockout diagnosed from sign-in logs |
| **Infrastructure as code and CI/CD** | [IaC Rebuild](three-tier-network-iac/) | Bicep deployed by GitHub Actions with OIDC (no stored secrets), what-if on every pull request |
| **Containers and Terraform** | [Clinic API](clinic-api/) · [Terraform](terraform-intro/) | A multi-stage, non-root Docker image scanned with Trivy (a HIGH CVE patched to zero); Terraform state secrets and drift detection proven hands-on |

### At a glance: network security

```mermaid
flowchart LR
    subgraph spoke["Spoke VNet"]
        vm["Workload VM<br/>(no public IP)"]
    end
    subgraph hub["Hub VNet"]
        fw["Azure Firewall<br/>default deny"]
    end
    vm -- "UDR 0.0.0.0/0" --> fw
    fw -- "allow: approved FQDN" --> net(("Internet"))
    fw -. "deny + log everything else" .-> logs[("Log Analytics")]

    user(("User")) -- "200" --> agw["App Gateway + WAF<br/>OWASP CRS 3.2, Prevention"]
    attacker(("Attacker")) -. "SQLi / XSS → 403" .-> agw
    agw --> app["App Service"]
    agw -. "WAF logs" .-> logs
```

---

## Projects

### Cloud security
| Project | What it demonstrates | Key result |
|---|---|---|
| [**Network Security: Azure Firewall + WAF**](network-security/) | Hub-spoke with **forced egress** (UDR, FQDN application rules, default deny), **Application Gateway WAF** rolled out Detection → Prevention, effective-route and backend-health troubleshooting | One approved site allowed and everything else denied; SQL injection and XSS blocked, proven in KQL |
| [**Vulnerability Management: Defender for Servers**](vulnerability-management/) | Defender for Servers Plan 2 **agentless scanning**, CVE prioritization by CVSS with Azure Resource Graph, targeted patching, two-layer verification | 225 vulnerable packages found; OpenSSL's 74 CVEs patched and confirmed cleared by re-scan |
| [**AI Security: Securing Microsoft Foundry**](ai-security/) | Defender CSPM and **Defender for AI services**, **guardrails** (harm filters, Prompt Shields, blocklist), project-scoped RBAC, key auth disabled, public access disabled, diagnostic logging | Jailbreak and blocklist prompts blocked, legitimate prompts answered; key calls rejected with 401 |
| [**Guardrails: Azure Policy + Defender for Cloud**](guardrails/) | **Audit → Deny**, **DeployIfNotExists** with a least-privilege managed identity and remediation tasks, Defender for Cloud benchmark triage, Activity Log evidence | A blocked insecure deployment, automatic logging enforcement, findings moved to Compliant |
| [**DevSecOps: Security Scanning in CI**](devsecops/) | Secret scanning plus push protection, Dependabot, CodeQL, **Checkov IaC scanning**, triage of true positives, false positives and accepted risks | 50 findings triaged, fixes validated by re-scan, plus a SAS token exposure the scanner missed |
| [**Mini-SOC: Defender for Cloud + Sentinel**](mini-soc/) | Microsoft Sentinel analytics rule (KQL, MITRE ATT&CK T1110), incident triage, just-in-time VM access, Azure Monitor Agent | A live brute-force attack detected, triaged and stopped; attacks dropped to zero |
| [**Identity Hardening**](identity-hardening/) | Entra ID break-glass account, Conditional Access, PIM, Access Reviews, SSPR, Key Vault with RBAC | A Conditional Access lockout diagnosed from sign-in logs and recovered |

### Infrastructure and IaC
| Project | What it demonstrates | Key result |
|---|---|---|
| [**IaC Rebuild: Three-Tier Network**](three-tier-network-iac/) | Bicep plus a **GitHub Actions** pipeline with **OIDC federated credentials**; `what-if` on pull request, deploy on merge | 16 resources deployed from one file and one push, with least-privilege pipeline access |
| [**Terraform: State, Secrets and Drift**](terraform-intro/) | Terraform (HCL) with `plan -out` / `apply`, implicit dependencies, state file security, `.gitignore` verified | A real access key found in plain-text state; portal drift caught by `plan` and reverted |
| [**CloudXeus Case Study**](cloudxeus-case-study/) | Modular Bicep: peered VNets, Azure Bastion, internal load balancer, IIS via Custom Script Extension, Key Vault references | A repeatable environment from code, every bug fixed from real deployment errors |
| [**Three-Tier Sandbox Network**](three-tier-sandbox-network/) | Segmented VNet, NSG deny-by-default between tiers, Bastion-only access, private endpoint plus private DNS, scoped RBAC | No public IP on any workload; storage reachable only privately |
| [**Clinic API: App Service + Azure SQL**](clinic-api/) | Spring Boot API on App Service; Entra-only Azure SQL; **managed identity** with a read-only database user; parameterized queries; **containerized** with a multi-stage, non-root Dockerfile | An app reading from SQL with no password anywhere; its image scanned with Trivy and patched to zero HIGH/CRITICAL |

### Operations
| Project | What it demonstrates | Key result |
|---|---|---|
| [**Monitoring & Backup**](monitoring-and-backup/) | Log Analytics, Azure Monitor Agent with data collection rules, Application Insights, KQL, alerts, Connection Monitor, Azure Backup | End-to-end observability and a verified recovery point |
| [**Storage, Compute & Governance**](storage-compute-governance/) | App Service, blob lifecycle policies, Azure Policy, VM Scale Sets behind a Standard Load Balancer, cloud-init | A policy proven by a denied deployment; load balancer failure modes reproduced |

---

## How I work

- **Observe, then enforce:** Policy *Audit* before *Deny*, WAF *Detection* before *Prevention*, Conditional Access *report-only* before *on*, scanner *soft-fail* before blocking.
- **Least privilege by default:** narrowly scoped roles and managed identities, private networking, no secrets in source control.
- **Verify from real state:** sign-in logs, the Activity Log, effective routes, `az` queries and KQL. "Succeeded" in a portal isn't proof.
- **Triage, don't just scan:** every finding becomes a fix, a documented false positive, or an accepted risk with a plan.
- **Cost discipline:** one resource group per project, prices checked first, and a teardown confirmed every time.

## Toolbox
**Azure:** Entra ID · RBAC · Azure Policy · Defender for Cloud · Microsoft Foundry · Microsoft Sentinel · Azure Firewall · Application Gateway WAF · NSGs · Private Endpoints · Key Vault · App Service · Azure SQL · Log Analytics · Azure Monitor · Azure Backup
**Code and automation:** Bicep · Terraform · Docker · Trivy · GitHub Actions (OIDC) · Azure CLI · PowerShell · Bash · KQL · Checkov · CodeQL
