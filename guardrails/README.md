# Guardrails: Azure Policy and Defender for Cloud

Security guardrails for an Azure subscription: policies that **report**, **block** and **automatically fix** insecure configuration, plus Defender for Cloud posture findings triaged, remediated and validated.

It answers a common question: *"How would you secure a new subscription without breaking the teams using it?"*

## Results at a glance

| Control | Effect | Evidence |
|---|---|---|
| Storage blob public access disallowed | **Audit → Deny** | Audit flagged a non-compliant account without blocking it; Deny then blocked a new one with `RequestDisallowedByPolicy` |
| Blob diagnostic logs sent to Log Analytics | **DeployIfNotExists** | A remediation task fixed 2 of 2 existing accounts; the Activity Log shows the policy's own managed identity creating the settings |
| Defender for Cloud: prevent shared key access | Benchmark finding | Fixed on all 3 storage accounts; the benchmark re-scan went **NonCompliant → Compliant** |
| Defender for Cloud: security contact and alert emails | Benchmark finding | Configured; high-severity alerts now notify the contact and subscription Owners |

## Part A: Audit first, then Deny

Built-in policy **"Storage account public access should be disallowed"** (`4fa4b6c0-31ca-4c0d-b10d-24b96f62a751`), assigned at resource-group scope.

1. **Audit:** a storage account with `allowBlobPublicAccess = true` **was created** and reported **NonCompliant**. Audit gives visibility without disrupting anyone.
2. **Deny:** the same request was **blocked**:
   ```
   (RequestDisallowedByPolicy) Resource 'stguard…' was disallowed by policy.
   policyAssignment: "Deny: storage blob public access"
   evaluatedExpressions:
     type == Microsoft.Storage/storageAccounts          → True
     id contains "/resourceGroups/aro-"                 → False  (built-in exclusion)
     properties.allowBlobPublicAccess == false          → False  (value was true)
   ```
   The `evaluatedExpressions` show the policy's logic step by step, which is how you answer a "my deployment was blocked" ticket.
3. **Compliant resources still deploy:** an account with public access disabled was created normally.
4. **Remediate and validate:** the original account was updated, and a compliance scan confirmed it **Compliant**.

**Exceptions:** if a team has a legitimate need, the answer is a **policy exemption** scoped to that resource, with a documented reason and an expiry date, not weakening or deleting the policy.

## Part B: DeployIfNotExists (the policy that fixes things)

Built-in policy **"Configure diagnostic settings for Blob Services to Log Analytics workspace"** (`b4fe1a3b-0715-4c6c-a5ea-ffc33cf823cb`).

- The assignment has a **system-assigned managed identity**, because DINE *creates* resources on my behalf, which Audit and Deny never do.
- That identity has only the two roles the policy definition lists, **Monitoring Contributor** and **Log Analytics Contributor**, scoped to the resource group (least privilege).
- A **remediation task** (`ReEvaluateCompliance`) fixed the accounts that existed before the assignment: **2 of 2 deployments succeeded**. The diagnostic settings were verified on the resources themselves, not just in the task's report.

### A real-world gotcha, tested with evidence

A storage account created **after** the assignment stayed **NonCompliant**: no diagnostic setting appeared. The resource IDs showed the policy targets the **`blobServices/default` child resource**, which Azure creates implicitly with the account, so no create event fired for the policy to react to.

**Test:** update the blob service directly (enabling 7-day soft delete, a useful data-protection setting in its own right). The Activity Log confirmed the theory:

| Time (UTC) | Caller | Operation |
|---|---|---|
| 16:52 | Policy managed identity | `diagnosticSettings/write` ×2 (the remediation task) |
| 17:48:01 | Me | `blobServices/write` (the soft-delete update) |
| **17:58:32** | **Policy managed identity** | `diagnosticSettings/write` (DINE, about 10 minutes later) |

**Takeaway:** DINE reacts to create/update events on its **target resource type**. For child resources Azure creates implicitly, rely on scheduled remediation tasks, or declare the child resource explicitly in IaC.

## Part C: Defender for Cloud posture

Defender's free foundational CSPM scores the subscription against the **Microsoft Cloud Security Benchmark**, which is itself a policy initiative (`SecurityCenterBuiltIn`) assigned at the subscription. Its storage findings appeared in the same compliance data as my own assignments.

**The secure score showed 4/4 (100%)**, but it was only measuring a few subscription-level controls. A high score isn't the same as being secure, so I worked from the findings themselves:

| Finding | Bucket | Outcome |
|---|---|---|
| Storage accounts should prevent shared key access | True positive | **Fixed** on all 3 accounts (`allowSharedKeyAccess = false`, forcing Entra ID auth). Benchmark re-scan: **Compliant** |
| Security contact email; high-severity alert emails | True positive | **Fixed:** contact set, High-severity alerts on, Owners notified |
| Storage should use private link / restrict network access | Accepted risk | Private endpoints add cost; production would use them with public access disabled |
| More than one subscription owner | Accepted risk | A single-admin environment; production would have 2–3 owners plus a break-glass account |
| Defender plans (Storage, Resource Manager, Defender CSPM) | Accepted risk | Paid per resource; production would enable them for critical workloads |

## Evidence

Subscription IDs are redacted.

**Assignment compliance:** the Deny guardrail at 100% (3 of 3 storage accounts) and the DINE assignment compliant. The benchmark initiative (ASC Default) stays non-compliant because of the accepted risks above.

![Policy compliance by assignment](images/policy-compliance.png)

**Remediation task:** `fix-blob-diag` completed, deploying diagnostic settings to the `blobServices/default` child resource of both pre-existing accounts.

![Remediation task, complete](images/remediation-task.png)

**Policy overview:** resource compliance is all-or-nothing across assignments, so storage accounts that pass my guardrails still count as non-compliant against the benchmark's private-link check.

![Policy overview dashboard](images/policy-overview.png)

## Lessons

- **Roll out guardrails in Audit before Deny.** Find out what's already non-compliant before anything gets blocked.
- **The compliance report describes the resource; it isn't the resource.** When a stale result disagreed with reality, the resource itself was the source of truth.
- **Test the theory, then prove it with logs.** The Activity Log answered *who* changed *what*, and *when*, which is the core of audit support.
- **"Standard" in a pricing list isn't automatically a charge, and "Free" isn't automatically safe.** Check what each entry is, then confirm in Cost Management.

## Reproduce it (Azure CLI)

```bash
RG=rg-guardrails-lab; LOC=eastus2
az group create -n $RG -l $LOC
SCOPE=$(az group show -n $RG --query id -o tsv)

# Part A: Audit, then Deny
POL=4fa4b6c0-31ca-4c0d-b10d-24b96f62a751
az policy assignment create -n audit-blob-public --policy $POL --scope $SCOPE --params '{"effect":{"value":"Audit"}}'
az policy assignment delete -n audit-blob-public --scope $SCOPE
az policy assignment create -n deny-blob-public --policy $POL --scope $SCOPE --params '{"effect":{"value":"Deny"}}'

# Part B: DeployIfNotExists with a managed identity and a remediation task
az monitor log-analytics workspace create -g $RG -n law-guardrails -l $LOC
LAW_ID=$(az monitor log-analytics workspace show -g $RG -n law-guardrails --query id -o tsv)
DINE=b4fe1a3b-0715-4c6c-a5ea-ffc33cf823cb
az policy assignment create -n dine-blob-diag --policy $DINE --scope $SCOPE \
  --mi-system-assigned --location $LOC --params "{\"logAnalytics\":{\"value\":\"$LAW_ID\"}}"
PRINCIPAL=$(az policy assignment show -n dine-blob-diag --scope $SCOPE --query identity.principalId -o tsv)
az role assignment create --assignee-object-id $PRINCIPAL --assignee-principal-type ServicePrincipal --role "Monitoring Contributor" --scope $SCOPE
az role assignment create --assignee-object-id $PRINCIPAL --assignee-principal-type ServicePrincipal --role "Log Analytics Contributor" --scope $SCOPE
az policy remediation create -n fix-blob-diag -g $RG --policy-assignment dine-blob-diag --resource-discovery-mode ReEvaluateCompliance

# Validate
az policy state trigger-scan -g $RG
az policy state list -g $RG --query "[].{state:complianceState, assignment:policyAssignmentName, resource:resourceId}" -o table
```

## Cost and teardown

Azure Policy and Defender's foundational CSPM are free; the storage accounts were empty and the workspace held a few KB of logs. **About $0.** Teardown: `az group delete -n rg-guardrails-lab --yes`, then confirm the group is gone.
