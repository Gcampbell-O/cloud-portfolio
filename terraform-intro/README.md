# Terraform: State, Secrets and Drift

A small Azure deployment in **Terraform** (HCL), built to understand what makes Terraform different from Bicep, which I use in my other projects: the **state file**, what it holds, and how Terraform detects and reverts **drift**.

## What it deploys

| Resource | Detail |
|---|---|
| Resource group | `rg-tf-intro`, tagged |
| Storage account | Name built from a `random_string` suffix (globally unique), **HTTPS only**, **TLS 1.2 minimum**, **anonymous blob access off** |
| Output | The storage account name |

[`main.tf`](main.tf) has five parts: required providers (`azurerm`, `random`), the provider (signs in with the existing Azure CLI login; the subscription comes from `ARM_SUBSCRIPTION_ID`, so **no subscription ID is written in code**), a variable, the resources, and an output.

## Workflow

```powershell
$env:ARM_SUBSCRIPTION_ID = az account show --query id -o tsv
terraform init                 # download the providers; writes .terraform.lock.hcl (committed, pins versions)
terraform plan -out tfplan     # preview, saved to a file
terraform apply tfplan         # apply exactly the plan that was reviewed
terraform state list           # what Terraform is tracking
terraform destroy
```

`plan -out` then `apply tfplan` is how a pipeline should work: the plan someone reviewed is exactly the plan that runs.

## What I proved

**1. Build order comes from references.** The storage account refers to the resource group's name and the random suffix, so Terraform built the suffix and the resource group first (in parallel, since they don't depend on each other), then the storage account. `destroy` walked the same graph backwards: storage account first, then the resource group. The storage account name showed `(known after apply)` in the plan because it's built from a value that didn't exist yet.

**2. The state file holds secrets in plain text.** `terraform state show` displays the storage account keys as `(sensitive value)`, but the raw `terraform.tfstate` contains the real `primary_access_key`. Checked without printing it:

```powershell
(Get-Content terraform.tfstate -Raw) -match '"primary_access_key": "[A-Za-z0-9+/=]{20,}'
True
```

So state never goes in Git. [`.gitignore`](.gitignore) excludes `*.tfstate`, saved plans and `.terraform/`, verified with `git check-ignore`. In a team, state belongs in a **remote backend** (an Azure Storage blob container) with **locking**, encryption and restricted access.

**3. Idempotent.** A second `plan` against unchanged infrastructure: *"No changes. Your infrastructure matches the configuration."*

**4. Drift detected and reverted.** I played the colleague who "quickly fixes something" in the portal and **enabled anonymous blob access** on the storage account. The next `plan` refreshed against real Azure state and flagged it:

```
~ resource "azurerm_storage_account" "st" {
    ~ allow_nested_items_to_be_public = true -> false
Plan: 0 to add, 1 to change, 0 to destroy.
```

`apply` put it back, and a final `plan` showed no changes. The code is the source of truth. In a pipeline, a scheduled `terraform plan -detailed-exitcode` (exit code 2 = changes) catches drift automatically, and limiting portal write access stops it at the source.

## Known gaps (deliberate, to stay focused on Terraform itself)

- `public_network_access_enabled` and `shared_access_key_enabled` are left at their defaults (`true`). In production: a private endpoint, and Entra-only access (`shared_access_key_enabled = false` with `storage_use_azuread = true` in the provider). Checkov would flag both.
- Local state. In production: an `azurerm` backend with state locking.

## Terraform vs Bicep, as I see it after using both

| | Bicep | Terraform |
|---|---|---|
| Scope | Azure only | Many providers: Azure, AWS, GCP, GitHub, Kubernetes… |
| State | None; Azure itself is the source of truth | A state file that maps code to real resources |
| Preview | `what-if` | `plan` |
| Drift | `what-if` shows differences | `plan` refreshes and shows the change back to code |

## Cost and teardown

About **$0**: one Standard LRS storage account for under an hour. `terraform destroy` removed all 3 resources, verified independently with `az group list`.
