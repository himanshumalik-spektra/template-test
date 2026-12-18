# template-test: azure-catalyst-day1

Test copy of the LabVM template for "Implement AI-ready modernization with Azure Catalyst - Day 1".

| File | Purpose |
|---|---|
| `deploy-02.json` | ARM template. Same as the original, except that it loads `configure-webvm.ps1` from this branch. |
| `deploy-02-parameters.json` | Parameter file, unchanged. |
| `configure-webvm.ps1` | Custom script extension. Downloads `logontask.ps1` and `Contoso-DC2-Inventory.csv` from this branch. |
| `Contoso-DC2-Inventory.csv` | DC2 server list for Lab 2 (UTF-8 with BOM, CRLF). Downloaded to `C:\LabFiles\Contoso-DC2-Inventory.csv`. |
| `logontask.ps1` | "Setup" logon task (Integration Runtime install), unchanged. |
