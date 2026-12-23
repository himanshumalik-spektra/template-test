# Build cloud-native AI apps and agents: Day 2 LabVM (CloudLabs build)

CloudLabs-ready Day 2 files (Lab 3: Azure HorizonDB / CaseCounsel, Lab 4: Foundry IQ). Every URL inside these files points at CloudLabs: the `experienceazure` blob or the `CloudLabsAI-Azure` GitHub repo. The Day 2 files are named `-02` so they don't overwrite the Day 1 `deploy-01.json` and `psscript-01.ps1`.

The tested version with test URLs is still on branch `build-cloud-native-ai-apps-day2`.

## Upload map

Raw base: `https://raw.githubusercontent.com/himanshumalik-spektra/template-test/refs/heads/build-cloud-native-ai-apps-day2-cloudlabs/build-cloud-native-ai-apps-and-agents/`
CloudLabs base: `https://experienceazure.blob.core.windows.net/templates/gps-sandbox/build-cloud-native-ai-apps-and-agents/`

| File (this branch) | Upload to (CloudLabs) |
|---|---|
| `Day-02/deploy-02.json` | `.../Day-02/deploy-02.json` |
| `Day-02/deploy-02.parameters.json` | `.../Day-02/deploy-02.parameters.json` |
| `scripts/psscript-02.ps1` | `.../scripts/psscript-02.ps1` (the template downloads it from this exact path) |
| `Day-02/rbac.json` | `.../Day-02/rbac.json` (replaces the current file) |
| `Day-02/policy.json` | `.../Day-02/policy.json` (replaces the current file) |

Lab files are not uploaded to the blob. The script clones `https://github.com/CloudLabsAI-Azure/bldaiappagntsdepth.git` (main) and copies `Cloudslice\Lab files` to `C:\LabFiles\lab file`. The Lab 3 and Lab 4 folders (`contoso-legal-horizondb-agent`, `Foundry-IQ`) are on `himanshumalik-spektra/bldaiappagntsdepth` main and reach CloudLabs main through a pull request.

## URLs changed from the test build

**Day-02/deploy-02.json** (was `deploy-01.json`)
- `scripturl`: raw template-test `scripts/psscript-01.ps1` → `https://experienceazure.blob.core.windows.net/templates/gps-sandbox/build-cloud-native-ai-apps-and-agents/scripts/psscript-02.ps1`
- `scriptPath`: `psscript-01.ps1` → `gps-sandbox/build-cloud-native-ai-apps-and-agents/scripts/psscript-02.ps1` (for blob files the Custom Script extension keeps the folder path below the container)

**scripts/psscript-02.ps1** (was `psscript-01.ps1`)
- `$repoUrl`: `https://github.com/himanshumalik-spektra/template-test.git` → `https://github.com/CloudLabsAI-Azure/bldaiappagntsdepth.git`
- `$repoBranch`: `build-cloud-native-ai-apps-day2` → `main`
- `$repoPath`: `C:\LabFiles\template-test` → `C:\LabFiles\bldaiappagntsdepth`
- `$expectedSrc`: `build-cloud-native-ai-apps-and-agents\labfiles` → `Cloudslice\Lab files`

**Day-02/deploy-02.parameters.json, rbac.json, policy.json**: no URLs inside. No change.

## Not changed
- No logon / scheduled task and no zip download exist in the template or script. The only logon item is a Docker Desktop shortcut in the all-users Startup folder; it has no URL.
- `AzureCreds.txt` / `AzureCreds.ps1` already come from `experienceazure/templates/cloudlabs-common/`.
- Vendor installers stay on vendor URLs: WSL MSI (github.com/microsoft/WSL releases) and Docker Desktop (desktop.docker.com). Copy them to the blob only if the VM network blocks those hosts.

## Before going live
1. Merge the fork's Lab 3 / Lab 4 lab files into `CloudLabsAI-Azure/bldaiappagntsdepth` main. The script clones main, so the VM gets whatever is there.
2. Upload the five files above.
3. Point the Day 2 ODL at `Day-02/deploy-02.json` and `Day-02/deploy-02.parameters.json`, and the custom role / policy at the new `rbac.json` / `policy.json`.
4. Deploy once and check `C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt` for the clone and copy lines.
