# Cloud Native Apps with Azure Services: Build Docker Images lab (test build)

Test copies of the CloudLabs deployment files for the "Build Docker Images for the Application" lab, with fixes from the December 2026 template review.

| File | Purpose |
|---|---|
| `deploy-01.json` | ARM template |
| `deploy-01.parameters.json` | CloudLabs parameter file (unchanged from `experienceazure/templates/cloud-native-application-architecture-v2/`) |
| `scripts/shellscript.sh` | Build agent (Ubuntu) setup script, called by the template's Linux Custom Script extension |
| `scripts/psscripts.ps1` | LabVM (Windows) setup script, called by the template's Windows Custom Script extension |
| `scripts/logontask.ps1` | LabVM logon task, downloaded by `psscripts.ps1` and run at first logon |

## Changes from the original

**deploy-01.json**
- Log Analytics workspace `contosotraders-<ID>`: SKU `standalone` (legacy) changed to `PerGB2018`.
- Output `Command to Connect to Build Agent VM`: trailing space removed so it matches the lab guide's inject key.
- Linux Custom Script extension now downloads `scripts/shellscript.sh` from this branch.
- Windows Custom Script extension now downloads `scripts/psscripts.ps1` from this branch (was `giritest1717/test/docker/`). The run path changed to `template-test/cloud-native-docker-fixes/cloud-native-docker/scripts/psscripts.ps1`, because the extension keeps every URL folder after the first one (the GitHub owner).
- Removed the trailing space from the script file name variable.

**scripts/shellscript.sh**
- Azure CLI installed with Microsoft's install script (the old `wheezy` repo line meant `az` was never installed).
- Removed `chmod 777 /home/admincontoso/.* -R`, which also matched `..` and made `/home` and `~/.ssh` world-writable.
- Added `chown -R` of the user's home folder at the end, so the root-created repo clone doesn't block the lab's `scp` step.
- Removed two dead lines (`python-software-properties`, `chmod` on a missing `nodesource_setup.sh`).
- Converted to LF line endings without a byte-order mark.

**scripts/psscripts.ps1**
- Downloads `logontask.ps1` from this branch (was `giritest1717/test/docker/`).
- `$vmAdminUsername` was the literal text `"adminusername"`, so trainer shadowing targeted a user that doesn't exist. Now uses `$adminUsername` (`admincontoso`).
- TLS forced to 1.2 (was a 1.0/1.1/1.2 string).

**scripts/logontask.ps1**
- Removed `Start-Process C:\Packages\extensions.bat` (nothing creates that file).

## Not changed yet
- **`CloudLabsAI-Azure/Cloud-Native-Application` is a private repo.** The VMs reach it without credentials, so these fail: `git clone` in `logontask.ps1` (LabVM, `C:\Workspaces\lab`) and `shellscript.sh` (build agent), and the `web.service.yml` / `web.deployment.yml` downloads in `psscripts.ps1` (404). Needs the repo made public, or the lab files hosted somewhere public, before the lab can work end to end.
- `cloudlabs-windows-functions.ps1` stays on `experienceazure/templates/cloudlabs-common/` so it still lands in `cloudlabs-common\`, where `psscripts.ps1` looks for it.
- Build agent image is still Ubuntu 20.04, because `mongodb-clients` (installed alongside Docker) does not exist on later releases.
