Param (
    [Parameter(Mandatory = $true)]
    [string]
    $AzureUserName,
    [string]
    $AzurePassword,
    [string]
    $AzureTenantID,
    [string]
    $AzureSubscriptionID,
    [string]
    $ODLID,
    [string]
    $DeploymentID,
    [string]
    $vmAdminUsername,
    [string]
    $adminPassword,
    [string]
    $trainerUserName,
    [string]
    $trainerUserPassword,
    [string]
    $GitHubUserName,
    [string]
    $GitHubOrg,
    [string]
    $GitHubProvisioningApi
)

Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls11

$path = pwd
$path=$path.Path

$commonscriptpath = "$path" + "\cloudlabs-common\cloudlabs-windows-functions.ps1"
. $commonscriptpath

# Run Imported functions from cloudlabs-windows-functions.ps1
WindowsServerCommon
CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID

Enable-CloudLabsEmbeddedShadow $vmAdminUsername $trainerUserName $trainerUserPassword

# GitHub EMU provisioning (same pattern as the github-copilot-sdlc lab; replaces Enable-GitHub).
# The VM holds no secret: the provisioning service reads the attendee, org, tier and access hours from
# this lab's ARM deployment using the VM's managed-identity token (Reader on the resource group).
# Registered as a SYSTEM startup task and started now, BEFORE the long Chocolatey installs, because the
# platform deletes the deployment record minutes after the lab deploys.
New-Item -ItemType Directory -Path 'C:\Packages\github-emu-provisioner' -Force | Out-Null
Copy-Item "$path\cloudlabs-common\Request-GitHubProvisioning.ps1" 'C:\Packages\github-emu-provisioner\' -Force
$ghArgs = "-ExecutionPolicy Bypass -NoProfile -File C:\Packages\github-emu-provisioner\Request-GitHubProvisioning.ps1 -ApiBaseUrl $GitHubProvisioningApi -DeploymentId $DeploymentID -LabName $ODLID"
$ghAction = New-ScheduledTaskAction -Execute 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' -Argument $ghArgs
$ghPrincipal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName 'GitHubProvisioning' -Action $ghAction -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal $ghPrincipal -Force | Out-Null
Start-ScheduledTask -TaskName 'GitHubProvisioning'

# GitHub username (<upn-prefix>_clabs) for git config in the lab (Exercise 9)
[System.Environment]::SetEnvironmentVariable('GitHubUserName', $GitHubUserName, [System.EnvironmentVariableTarget]::Machine)

#Use the commonfunction to install the required files for cloudlabsagent service
CloudlabsManualAgent Install

#Installing Pre-requesites
InstallVSCode
InstallGitTools
InstallNodeJS
InstallPython

Install-ChocoPackage -PackageName "intellijidea-community"

Install-ChocoPackage -PackageName "sql-server-express" -AdditionalArgs "--install-arguments=/SQLSYSADMINACCOUNTS=$env:COMPUTERNAME\$vmAdminUsername"

Install-ChocoPackage -PackageName "sql-server-management-studio" -AdditionalArgs "--version=22.8.2"

Import-Module $env:ChocolateyInstall\helpers\chocolateyProfile.psm1
refreshenv

# DownloadFiles
$WebClient = New-Object System.Net.WebClient
$WebClient.DownloadFile("https://experienceazure.blob.core.windows.net/templates/github-copilot-innovation-workshop/updated081024/logon-task.ps1","C:\Packages\logon-task.ps1")

# Scheduled Task to Run PostConfig.ps1 screen on logon
$Trigger= New-ScheduledTaskTrigger -AtLogOn
$User= "$($env:ComputerName)\azureuser"
$Action= New-ScheduledTaskAction -Execute "C:\Windows\System32\WindowsPowerShell\v1.0\Powershell.exe" -Argument "-executionPolicy Unrestricted -WindowStyle Hidden -File C:\Packages\logon-task.ps1"
$Settings = New-ScheduledTaskSettingsSet -Hidden
Register-ScheduledTask -TaskName "logontask" -Trigger $Trigger -User $User -Action $Action -Settings $Settings -RunLevel Highest -Force

# Record any package that failed all retries and the winget fallback.
Get-ChocoInstallReport

Stop-Transcript
Restart-Computer -Force