# Custom Azure Policy – Build cloud-native AI apps and agents, Day 1

One **deny** policy that allows only what Lab 01 (Contoso Air on AKS Automatic) and Lab 02 (Caldova on Container Apps Express, Sandboxes and Foundry) create. It replaces the policy that blocked Lab 02 during testing.

| File | Use |
|---|---|
| `policy-rule.json` | Just the `if/then` rule (no parameters) – paste into the CloudLabs **Custom ARM Policy** field |
| `policy-definition.json` | Full policy definition (`mode: All`, no parameters) |
| `policy-deploy.json` | Subscription-scope ARM template that creates the definition **and** assigns it – for testing in your own subscription |

## What it enforces

| Check | Allowed |
|---|---|
| Resource types | 90 types: lab VM + networking, AKS Automatic and its node resources, ACR, Key Vault, managed identities + federated credentials, Service Connector, Azure OpenAI / Foundry (accounts, projects, connections, capability hosts, deployments), Container Apps (Express environments, apps, **sandboxGroups** and children), Log Analytics, Application Insights, Azure Monitor workspace, data collection rules, alerts, Grafana, storage (Cloud Shell) |
| Locations | centralus (lab VM), eastus, eastus2, westeurope (Lab 01), **westus3** (Lab 02), global |
| Lab VM size | Standard_D2s_v5 / v3, Standard_D4s_v5 / v3 |
| Container Registry SKU | Basic (Lab 02), Standard (Lab 01) |
| Log Analytics SKU | PerGB2018 – **only checked when the request sets a SKU** (Lab 02's template doesn't, which is what the old policy blocked) |
| Cognitive Services | kind **OpenAI** (Lab 01) or **AIServices** (Lab 02), SKU S0 |
| Model deployments | **gpt-5.4-mini** (Lab 01, 200K) and **gpt-5.2** (Lab 02, 40K), GlobalStandard, capacity ≤ 200 |
| Storage SKU | Standard_LRS / GRS / ZRS |

All optional SKU fields use "exists and not in", so a request that leaves the SKU to the default isn't denied.

## Before using it

1. **Lab VM region:** the ODL deployed the VM in **centralus** in testing (included). If it uses another region, add it to the location list in all three files.
2. **AKS node sizes** aren't restricted: AKS Automatic's node autoprovisioning picks VM sizes itself.
3. **Confirm the policy aliases** in the test subscription (they're standard, but the model alias is newer):
   ```bash
   az provider show --namespace Microsoft.CognitiveServices --expand "resourceTypes/aliases" \
     --query "resourceTypes[?resourceType=='accounts/deployments'].aliases[].name" -o tsv
   ```
   Expect `.../deployments/model.name`, `.../deployments/sku.name` and `.../deployments/sku.capacity`.
4. **Test:** deploy `policy-deploy.json` at subscription scope, then run Lab 01's `az deployment group create` and Lab 02's `azd up`. Both must pass; anything denied shows the type or field in the error.
   ```bash
   az deployment sub create --location westus3 --template-file policy-deploy.json --parameters DeploymentID=test
   ```
5. This policy covers **Day 1 only**. Day 2 (HorizonDB, Foundry IQ, Defender) needs its own types.
