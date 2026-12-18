# template-test: azure-catalyst-day1

Test copy of the LabVM template for "Implement AI-ready modernization with Azure Catalyst - Day 1".

| File | Purpose |
|---|---|
| `deploy-02.json` | ARM template. Same as the original, except that it loads `configure-webvm.ps1` from this branch. |
| `deploy-02-parameters.json` | Parameter file, unchanged. |
| `configure-webvm.ps1` | Custom script extension. Adds the `CreateDC2Inventory` logon task and downloads `logontask.ps1` from this branch. |
| `logontask.ps1` | "Setup" logon task (Integration Runtime install), unchanged. |

The `CreateDC2Inventory` logon task writes `C:\LabFiles\Contoso-DC2-Inventory.csv` (the DC2 server list for Lab 2) at the first logon of `demouser`, then removes itself. Log: `C:\WindowsAzure\Logs\dc2csvlogontask.txt`.
