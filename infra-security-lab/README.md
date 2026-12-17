# infra-security-lab (Secure application) - template update

Updated copies of the CloudLabs templates for the Microsoft Azure Infrastructure and Application Security workshop, "Secure application" exercise.

| ODL template | Resource group | Template | Parameters |
|---|---|---|---|
| 11275 (RG - 01) | FirewallVM-rg | deploy-01.json | deploy-01.parameters.json |
| 8067 (RG - 02) | Labvm | deploy-02.json | deploy-02.parameters.json |

The CustomScriptExtension downloads `scripts/psscript-01.ps1` and `scripts/psscript-02.ps1` from the CloudLabs blob `https://experienceazure.blob.core.windows.net/templates/infra-security-lab/scripts/` (variable `scriptBaseUrl` in each template), together with the shared `cloudlabs-common/cloudlabs-windows-functions.ps1`. Upload the files in this folder to `templates/infra-security-lab/` on that blob, keeping the `scripts/` subfolder, before deploying.

## Changes (December 2026)

- **T1** Key Vault apiVersion 2019-09-01 to 2026-02-01 (older versions retire 27 Feb 2027), with `enableRbacAuthorization: false` so the DemoIdentity access policy keeps working.
- **T2** psscript-01: Microsoft cloud security benchmark assignment looks the initiative up by its definition ID (display name changed; Az.Resources 7+ dropped `.Properties.displayName`), skips if already assigned, and every Defender call is wrapped in try/catch.
- **T10** `trainerUserPassword` and `AppSecret` are now `securestring` in both templates. Outputs keep their names (they feed Environment Details and guide inject keys); hide trainer values with "Excluding Output Parameters" in CloudLabs.
- **T11** All API versions updated to current stable versions (Network 2024-05-01, Compute 2024-03-01, Storage 2023-05-01, Web 2023-12-01, Log Analytics 2023-09-01 instead of a preview, Managed Identity 2023-01-31). Schema moved to 2019-04-01. CustomScriptExtension handler 1.10.
- **T12** psscript-01: `$Location` is passed in from the template, the Home.html/index.html overwrite is fixed, only TLS 1.2 is enabled, Azure CLI is no longer pinned to 2.54.0, `refreshenv` is replaced with a PATH rebuild. psscript-02: TLS 1.2 only; the no-op `InstallCloudLabsShadow` is replaced with `Enable-CloudLabsEmbeddedShadow`.
- **T13** No hard-coded `FirewallVM-rg`/`vnet` IDs (all `resourceId()`); `firewallsubnetName` now names the Azure Firewall subnet (value must be `AzureFirewallSubnet`); `azuserobjectid` is now passed to psscript-02, which already expected it for `CreateCredFile`. DNS outputs read the public IP FQDN.
- Both scripts find `cloudlabs-windows-functions.ps1` whether the extension saved it in `cloudlabs-common\` (blob) or flat, and download it if neither exists.

Not changed in the templates: T3 (Front Door origin names) is a lab guide fix. The origins are `owasp-mainjump<DeploymentID>.azurewebsites.net` and `owasp-stage<DeploymentID>.azurewebsites.net`.
