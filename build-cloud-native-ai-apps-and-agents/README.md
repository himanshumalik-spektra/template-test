# Build cloud-native AI apps and agents: Day 2 LabVM (test build)

Test copy of the CloudLabs LabVM template for Day 2 (Lab 3: Azure HorizonDB / CaseCounsel, Lab 4: Foundry IQ), with the changes the new technofocus Lab 3 needs. Everything is served from this branch (`build-cloud-native-ai-apps-day2`), so the template can be tested before the files go to `experienceazure`.

| File | Purpose |
|---|---|
| `deploy-01.json` | ARM template (LabVM). Downloads `scripts/psscript-01.ps1` from this branch |
| `deploy-01.parameters.json` | CloudLabs parameter file (unchanged from `experienceazure/templates/gps-sandbox/build-cloud-native-ai-apps-and-agents/`) |
| `scripts/psscript-01.ps1` | LabVM setup script, run by the template's Custom Script extension |
| `labfiles/contoso-legal-horizondb-agent/` | Lab 3 files, copied to `C:\LabFiles\lab file\contoso-legal-horizondb-agent` |
| `labfiles/Foundry-IQ/` | Lab 4 files, copied to `C:\LabFiles\lab file\Foundry-IQ` |

Raw URL of the setup script:
`https://raw.githubusercontent.com/himanshumalik-spektra/template-test/refs/heads/build-cloud-native-ai-apps-day2/build-cloud-native-ai-apps-and-agents/scripts/psscript-01.ps1`

## Changes from the original

**deploy-01.json**
- `scripturl` now points at `scripts/psscript-01.ps1` on this branch (was the `experienceazure` blob).
- `scriptPath` is now `psscript-01.ps1`. The Custom Script extension keeps the folder path below the container only for Azure Blob Storage files; this follows the same pattern as `deploy.json` on `main`, which runs its GitHub-hosted script as `-File psscript.ps1`.

**scripts/psscript-01.ps1**
- Lab files: clones this repo (`--depth 1`, this branch only) and copies `build-cloud-native-ai-apps-and-agents\labfiles\*` to `C:\LabFiles\lab file` (was a clone of `technofocus-pte/bldaiappagntsdepth` main, copying `Cloudslice\Lab files`).
- Lab 3 folder flattening: if the folder is nested twice, as it is in the technofocus repo, it is moved up one level. On this branch the folder is already flat, so the step does nothing; it is kept so the script matches the production version.
- Installs PowerShell 7 (`choco install powershell-core`): Lab 3 runs `deploy-lab.ps1` and `write-env.ps1` in pwsh.
- Upgrades Azure CLI (`choco upgrade azure-cli`): the preview `horizondb` CLI extension needs Azure CLI 2.86 or later.
- Adds the VS Code PostgreSQL extension (`ms-ossdata.vscode-pgsql`).

**labfiles/contoso-legal-horizondb-agent**
- From technofocus `TF-Labguides` (14 Dec 2026), with the doubled folder removed and the script defaults changed from `ResourceGroup1` to `Cloud-Native` (`deploy-lab.ps1`, `write-env.ps1`, `README.md`). The lab guide passes `-ResourceGroup Cloud-Native` anyway.

**labfiles/Foundry-IQ**
- Unchanged (identical in technofocus and CloudLabs).

## Notes
- Only the Lab 3 and Lab 4 files are copied. Day 1 files (for example `ai-finops-cloud-native-agents`) are not on this branch, so use this template for Day 2 testing only.
- Python 3.14 (`choco install python314`) is fine for Lab 3: every package in `requirements.txt` has a Windows wheel for 3.14.
- Not set by this template (ODL or subscription settings): `Microsoft.HorizonDb` and `Microsoft.CognitiveServices` provider registration, HorizonDB allowed by policy and available in the `Cloud-Native` region, and gpt-5.4 quota for Lab 3 (250K TPM) plus Lab 4 (100K TPM in eastus).
- After a test deployment, check `C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt` on the VM for the clone, copy and choco output.

## Moving to production
1. Upload `scripts/psscript-01.ps1` to `experienceazure/templates/gps-sandbox/build-cloud-native-ai-apps-and-agents/scripts/`, with the lab-files block set back to the production repo.
2. Restore `scripturl` and `scriptPath` in `deploy-01.json` to the blob values.
