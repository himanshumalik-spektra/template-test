# Build cloud-native AI apps and agents – CloudLabs template (Day 1: Lab 01 + Lab 02)

Based on the current template
`templates/gps-sandbox/build-cloud-native-ai-apps-and-agents/deploy-01.json` and `scripts/psscript-01.ps1`.
Everything Lab 01 needs is unchanged; the Lab 02 (Caldova / LAB722 multi-agent research platform) items are added.

| File | Purpose |
|---|---|
| `deploy-01.json` | Lab VM (unchanged) + **new** empty resource group `lab02-rg-<DeploymentID>` in **westus3** + new outputs |
| `param-01.json` | CloudLabs parameter file (same parameters as before) |
| `scripts/psscript-01.ps1` | VM Custom Script Extension: Lab 01 setup (unchanged) + **new** Lab 02 block |
| `policy/` | **New** custom Azure Policy for Lab 01 + Lab 02 (see `policy/README.md`) |
| `scripts/cleanup-01.ps1` | **New** clean-up: deletes the Lab 02 Entra app registration (and optionally the Lab 02 resource group) |

## What changed

### deploy-01.json
- `scripturl` now comes from `scriptBaseUrl`, which points at this branch on GitHub for testing.
  **Before release**, upload `scripts/psscript-01.ps1` to the blob container and set:
  - `scriptBaseUrl` = `https://experienceazure.blob.core.windows.net/templates/gps-sandbox/build-cloud-native-ai-apps-and-agents/scripts/`
  - `scriptPath` = `gps-sandbox/build-cloud-native-ai-apps-and-agents/scripts/psscript-01.ps1`
  (for blob URLs the extension keeps the path below the container; for GitHub raw URLs it's just the file name).
- New nested **subscription-scope** deployment that creates the resource group **`lab02-rg-<DeploymentID>`** in **westus3**, tagged `lab: LAB722`. It's deliberately empty: azd's pre-check fails if the group holds anything else, so the lab VM stays in the CloudLabs resource group. The deploying identity needs `Microsoft.Resources/subscriptions/resourceGroups/write` and `Microsoft.Resources/deployments/write` at subscription scope.
- New outputs: **Lab02 Resource Group**, **Lab02 Region**.

### scripts/psscript-01.ps1 – new "Lab 02" block (runs before the reboot)
Each step is wrapped so a failure is logged in `C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt` and doesn't stop the Lab 01 setup.

| Step | Why | Installed to |
|---|---|---|
| PowerShell 7 | Lab scripts need 7.3+ | `C:\Program Files\PowerShell\7` |
| Python 3.13.17 | The image's choco `python314` can't build DuckDB / pydantic-core | `C:\Program Files\Python313`, launcher `C:\Windows\py.exe` |
| Azure CLI (latest MSI) | Lab needs 2.86+; the image has 2.82 | machine-wide |
| Azure Developer CLI | Lab needs 1.35.1+; the MSI defaults to per-user, so it's extracted (signature checked) | `C:\Program Files\Azure Dev CLI` + machine PATH |
| aca Sandbox CLI | Its installer is per-user; installed with `-InstallDir` | `C:\Program Files\aca\bin` + machine PATH |
| Lab source | `technofocus-pte/agenticappsonazurecontainerapps` | `C:\LabFiles\agenticappsonazurecontainerapps` |
| `.venv` + pip packages | Saves learners 5–8 minutes; built with Python 3.13 | `...\agenticappsonazurecontainerapps\.venv` |
| Unblock `.ps1` files, grant `Users` Modify on the repo | azd writes `.azure` and `.build-contexts` in the repo | – |

No winget is used (the image has none). Nothing for Lab 01 was removed, including Docker Desktop and its start-up shortcut.

## ODL / subscription settings the template can't set

These must be configured in the CloudLabs ODL before Lab 02 works:

1. **Azure Policy.** The current policy (`Cloud-Native24371-<id>-PolicyDefinition` in testing) blocked `azd up`. Replace it with `policy/policy-rule.json`, which allows:
   - `Microsoft.OperationalInsights/workspaces` (the template doesn't set the PerGB2018 SKU explicitly)
   - `Microsoft.ContainerRegistry/registries` with SKU **Basic**
   - `Microsoft.CognitiveServices/accounts` kind **AIServices**, and `accounts/deployments` model **gpt-5.2** (GlobalStandard)
   - `Microsoft.App/managedEnvironments` (Express), `Microsoft.App/containerApps`, `Microsoft.App/sandboxGroups` (and child resources)
   - `Microsoft.ManagedIdentity/userAssignedIdentities`, `Microsoft.Insights/components`, `Microsoft.Authorization/roleAssignments`
   - location **westus3**
2. **Resource providers registered:** Microsoft.App, Microsoft.CognitiveServices, Microsoft.ContainerRegistry, Microsoft.ManagedIdentity, Microsoft.OperationalInsights, Microsoft.Insights (Lab 02), plus Microsoft.ContainerService, Microsoft.DevHub, Microsoft.PolicyInsights, Microsoft.ServiceLinker and Microsoft.CloudShell (Lab 01; Cloud Shell warns when Microsoft.CloudShell isn't registered).
3. **gpt-5.2 GlobalStandard quota in westus3:** at least 40K TPM per learner (the test subscription had 250K, so 6 learners per subscription at most).
4. **Lab user RBAC:** Owner (or User Access Administrator / RBAC Administrator) on the subscription or on `lab02-rg-<DeploymentID>`, because the deployment creates role assignments.
5. **Entra ID:** the lab user can register applications.
6. **Temporary Access Pass** valid for the whole lab (3+ hours), and no extra MFA prompt when the deployment writes the Foundry connection.
7. **Clean-up:** run `scripts/cleanup-01.ps1 -DeploymentID <id>` (signed in with an identity that can delete app registrations) when the lab ends. Deleting the resource groups doesn't remove the Entra app registration.

## Lab guide follow-up

Once this template is live, shorten Lab 02, Exercise 1 in `himanshumalik-spektra/bldaiappagntsdepth` (branch `lab02-caldova`):
- Tasks 1–3 (installs) → one "check the versions" step.
- Task 4 → `Set-Location C:\LabFiles\agenticappsonazurecontainerapps` and check that `.venv` exists.
- Task 6, step 5 → check that `lab02-rg-<DeploymentID>` exists in westus3 and is empty, instead of creating it.

## Status

- JSON validated; PowerShell parsed with no errors.
- Each Lab 02 install command was tested by hand on the lab VM. The template and script as a whole have **not** been deployed yet: run one test deployment from CloudLabs.
