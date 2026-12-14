# SIEM with Microsoft Sentinel - Deploy Microsoft Defender for Cloud: CloudLabs template

Lab guide: `CloudLabsAI-Azure/SIEM-with-Sentinel`, masterdoc `labguide/masterdocs/guidedmasterdoc2.json`
(`Getting-Started02.md`, `lab02.md`).

Status: **not deployed yet.** Run one test deployment before publishing (see "Test deployment").

## What one deployment creates

| Item | Detail |
|---|---|
| Lab VM | `svm-<DeploymentID>` (same name and DNS label as the earlier lab02 template), Spektra `cloudlabs-windows-jumpvm` / `win2019` / `latest` (same image as the working Implement-Agent-365-to-observe template), `Standard_D4s_v5`, Premium SSD 128 GB, no Trusted Launch (security type left at the API default, Standard) |
| Network | NSG (RDP 3389, and 2179 for the CloudLabs "Enable Hyper-V Guest VMs over HTTPS" option, as in the earlier lab02 template), VNet 10.0.0.0/16, Standard public IP with DNS label, NIC |
| Hyper-V | Role + Hyper-V Manager, internal switch `VM1-NAT`, NAT 192.168.100.0/24 (host 192.168.100.1) |
| VM1 | Nested Windows Server 2022 Datacenter evaluation, Generation 1, 2 vCPU, 4 GB, IP 192.168.100.10, left **running** |
| VM1 settings | Computer name VM1, Administrator password = `VM1 Password` output, Azure IMDS blocked (needed for Azure Arc on a machine hosted in Azure), Azure Portal desktop shortcut, Edge first-run and Server Manager pop-ups off |
| Lab VM desktop | `Hyper-V Manager` and `Azure Portal` shortcuts (Public Desktop), `AzureCreds.txt` |

Nothing else is pre-created: learners create `sentinelworkspace`, enable the Defender plans and onboard VM1 to Azure Arc themselves (those are the lab objectives).

## Files

```
SIEM-Sentinel-Deploy-Defender-for-Cloud/
├── deploy-01.json                 ARM template (userData bootstrap)
├── deploy-01.parameters.json      platform tokens
├── scripts/
│   ├── psscript-01.ps1            SYSTEM, first boot: Hyper-V, VM1 disk + unattend, shortcuts, reboot
│   └── logontask-01.ps1           first logon: NAT, VM1 create/configure, validation, final status
└── policy/
    ├── usagepolicy.json
    ├── armpolicy-01.json
    └── armrbac-01.json
```

## Platform steps

0. **Testing from GitHub (current setting):** `scripturlLabVM` in `deploy-01.json` and `$templateBaseUrl` in
   `psscript-01.ps1` point at the raw GitHub files on the `defender-for-cloud-lab-template` branch of
   `himanshumalik-spektra/template-test` (the repo must stay public for the VM to download them).
   Switch both back to the blob paths below before publishing.
1. **Upload** the folder to the template blob so the paths are exactly
   `https://experienceazure.blob.core.windows.net/templates/SIEM-Sentinel-Deploy-Defender-for-Cloud/scripts/psscript-01.ps1`
   and `.../scripts/logontask-01.ps1`. If you use another folder name, change `scripturlLabVM` in
   `deploy-01.json` and `$templateBaseUrl` in `psscript-01.ps1` to match.
2. **Register** every file in `AZ-Templates.deployproj` (CloudEasyTemplates):
   ```xml
   <Content Include="SIEM-Sentinel-Deploy-Defender-for-Cloud\deploy-01.json"><CopyToOutputDirectory>Always</CopyToOutputDirectory></Content>
   <Content Include="SIEM-Sentinel-Deploy-Defender-for-Cloud\deploy-01.parameters.json"><CopyToOutputDirectory>Always</CopyToOutputDirectory></Content>
   <Content Include="SIEM-Sentinel-Deploy-Defender-for-Cloud\scripts\psscript-01.ps1"><CopyToOutputDirectory>Always</CopyToOutputDirectory></Content>
   <Content Include="SIEM-Sentinel-Deploy-Defender-for-Cloud\scripts\logontask-01.ps1"><CopyToOutputDirectory>Always</CopyToOutputDirectory></Content>
   <Content Include="SIEM-Sentinel-Deploy-Defender-for-Cloud\policy\usagepolicy.json"><CopyToOutputDirectory>Always</CopyToOutputDirectory></Content>
   <Content Include="SIEM-Sentinel-Deploy-Defender-for-Cloud\policy\armpolicy-01.json"><CopyToOutputDirectory>Always</CopyToOutputDirectory></Content>
   <Content Include="SIEM-Sentinel-Deploy-Defender-for-Cloud\policy\armrbac-01.json"><CopyToOutputDirectory>Always</CopyToOutputDirectory></Content>
   ```
3. **CloudLabs template settings**
   - Subscription type: **Dedicated Subscription**. Enabling Defender plans (`Microsoft.Security/pricings`), Environment settings and Arc onboarding need subscription-level rights; the custom role only covers the resource group.
   - Learner role on the subscription: **Owner**, or Contributor + Security Admin. Microsoft Sentinel Contributor is also needed if the Ignite 2026 version of the guide connects the workspace in the Defender portal.
   - Resource group name: **`sentinel-rg`** (the guide selects `ResourceGroup (sentinel-rg)` and the Cloud Shell commands use it).
   - Region: one where `Standard_D4s_v5` is available.
   - Virtual Machine Configuration (browser RDP): DNS from `VM DNS name`, user name from `VM Username`, password from `VM Password` (the names the existing lab02 CloudLabs template already uses; if the VM panel is missing and only the guide shows, this mapping does not match the outputs).
   - Enable VM Shadow: trainer user name `instructor`, password from `Trainer Password`.
   - Excluding Output Parameters: `Trainer Password`.
   - Policies: `armpolicy-01.json`, `armrbac-01.json`, `usagepolicy.json`.
4. **Resource providers** (dedicated subscription, before the event if the learner cannot register them):
   `Microsoft.OperationalInsights`, `Microsoft.OperationsManagement`, `Microsoft.SecurityInsights`, `Microsoft.Security`,
   `Microsoft.HybridCompute`, `Microsoft.GuestConfiguration`, `Microsoft.HybridConnectivity`, `Microsoft.AzureArcData`, `Microsoft.Insights`.

## Outputs (Environment Details and inject keys)

| Output | Used in the guide |
|---|---|
| `DeploymentID`, `VM DNS name`, `VM Username`, `VM Password` | Environment tab, browser RDP (Virtual Machine Configuration) |
| `Resource group Region` | `lab02.md` inject key |
| `Subscription ID` | Environment tab |
| `Trainer Password` | VM shadow (hide from learners) |
| `VM1 Password` | `lab02.md` Task 3: `<inject key="VM1 Password" enableCopy="true"/>` (same spelling as today) |

Output names are copied exactly from the earlier lab02 template (including the lowercase `name` in `VM DNS name`). Do not rename them. `AzureAdUserEmail` and `AzureAdUserPassword` are platform values.

## Timings and status

| Stage | Typical time |
|---|---|
| ARM deployment | 3-5 min |
| psscript (Hyper-V, ~10 GB VHD download, unattend) | 10-20 min, then reboot |
| logontask (VM1 first boot + configuration + validation) | 10-20 min |

Status: `Pending` after psscript, then `Succeeded`, or `Failed` with the names of the checks that failed. Logs on the lab VM:
`C:\WindowsAzure\Logs\userdatalogs.txt` (userData wrapper), `CloudLabsCustomScriptExtension.txt` (psscript), `CloudLabsLogOnTask.txt` (logontask), `validationstatus.txt`.
Re-run setup without redeploying: `Enable-ScheduledTask runuserdata; Start-ScheduledTask runuserdata`.

## Things to confirm in the test deployment

1. **VHD link.** `$vm1VhdUrl` in `psscript-01.ps1` is the Windows Server 2022 evaluation "VHD download" link. Confirm it still resolves to the VHD (about 10 GB); for large events copy the VHD to the template blob and point the variable there.
2. **Image**: `cloudlabs-windows-jumpvm` / `win2019` / `latest`, copied from the working Implement-Agent-365-to-observe template. Optionally pin the version: `az vm image list --publisher Spektra --offer cloudlabs-windows-jumpvm --sku win2019 --all -o table`.
3. **Nested virtualization** on `Standard_D4s_v5`: psscript fails with a clear message if the Hyper-V role cannot install. If your subscription defaults new VMs to Trusted Launch, add `"securityProfile": { "securityType": "Standard" }` to the VM.
4. **VM1 internet through NAT** (DNS 168.63.129.16, fallback 8.8.8.8): the logontask checks `management.azure.com:443` from inside VM1.
5. **Arc onboarding from VM1** with the portal script, then VM1 in Defender for Cloud Inventory.
6. **Evaluation licence**: VM1 must activate online within 10 days; the 180-day evaluation is far longer than any lab.

## Guide changes this template implies

- Task 3 step 1: "select the **Hyper-V Manager** icon on the desktop" (the template creates a desktop shortcut; a taskbar pin is not scripted). VM1 is already running, so the Start step is the existing "skip" path.
- Task 3: the Microsoft Monitoring Agent steps (workspace ID, shared key, MMASetup download and wizard) are not supported by this template's design and should be removed (agent retired 31 Aug 2024).
- VM1 user name is `Administrator`.

## Security notes

- All passwords are platform-generated (`GEN-PASSWORD`, `GET-AZUSER-PASSWORD`) and disposable. userData carries them in plain text (CloudLabs disposable-credential model).
- psscript writes the VM1 password to `C:\VMs\VM1\vm1.secret` (Administrators and SYSTEM only) for the logontask, which deletes it at the end with the autologon password.
