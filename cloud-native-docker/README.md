# Cloud Native Apps with Azure Services: Build Docker Images lab (test build)

Test copies of the CloudLabs deployment files for the "Build Docker Images for the Application" lab, with fixes from the December 2026 template review.

| File | Purpose |
|---|---|
| `deploy-01.json` | ARM template |
| `deploy-01.parameters.json` | CloudLabs parameter file (unchanged from `experienceazure/templates/cloud-native-application-architecture-v2/`) |
| `scripts/shellscript.sh` | Build agent (Ubuntu) setup script, called by the template's Linux Custom Script extension |

## Changes from the original

**deploy-01.json**
- Log Analytics workspace `contosotraders-<ID>`: SKU `standalone` (legacy) changed to `PerGB2018`.
- Output `Command to Connect to Build Agent VM`: trailing space removed so it matches the lab guide's inject key.
- Linux Custom Script extension now downloads `scripts/shellscript.sh` from this branch.
- Removed the trailing space from the script file name variable.

**scripts/shellscript.sh**
- Azure CLI installed with Microsoft's install script (the old `wheezy` repo line meant `az` was never installed).
- Removed `chmod 777 /home/admincontoso/.* -R`, which also matched `..` and made `/home` and `~/.ssh` world-writable.
- Added `chown -R` of the user's home folder at the end, so the root-created repo clone doesn't block the lab's `scp` step.
- Removed two dead lines (`python-software-properties`, `chmod` on a missing `nodesource_setup.sh`).
- Converted to LF line endings without a byte-order mark.

## Not changed yet
- The Windows LabVM extension still downloads `psscripts.ps1` (and through it `logontask.ps1`) from `giritest1717.blob.core.windows.net/test/docker/`. Windows Custom Script keeps the blob folder path (`docker/psscripts.ps1`), so move those files together, keeping the folder, before release.
- Build agent image is still Ubuntu 20.04, because `mongodb-clients` (installed alongside Docker) does not exist on later releases.
