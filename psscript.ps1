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
    # GitHub EMU provisioning service (deploy-01.json variable gitHubProvisioningApi)
    [string]
    $GitHubProvisioningApi
)

Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append
[Net.ServicePointManager]::SecurityProtocol = "tls12, tls11, tls"

# Import Common Functions
# The Custom Script Extension downloads every fileUris entry keeping its path below the container:
#   <working dir>\cloudlabs-common\cloudlabs-windows-functions.ps1
#   <working dir>\cloudlabs-common\Request-GitHubProvisioning.ps1
#   <working dir>\<labScriptsFolder>\psscript-01.ps1 and Setup-FinOpsHub.ps1   ($PSScriptRoot)
$path = pwd
$path = $path.Path

$commonscriptpath = "$path" + "\cloudlabs-common\cloudlabs-windows-functions.ps1"
. $commonscriptpath

# Run Imported functions from cloudlabs-windows-functions.ps1
WindowsServerCommon
CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID
Enable-CloudLabsEmbeddedShadow $vmAdminUsername $trainerUserName $trainerUserPassword

# GitHub EMU provisioning (same as the CloudLabs GitHub labs). The VM holds no secret and names no
# attendee or tier: the provisioning service reads them from this lab's ARM deployment, using the
# VM's own managed-identity token (Reader on the resource group, granted in deploy-01.json). Runs as
# a SYSTEM startup task, retries until the Reader role has propagated, and exits at once on later
# boots. Writes GitHubUserName / GitHubSignIn to C:\LabFiles\AzureCreds.txt and the desktop copy.
New-Item -ItemType Directory -Path 'C:\Packages\github-emu-provisioner' -Force | Out-Null
Copy-Item "$path\cloudlabs-common\Request-GitHubProvisioning.ps1" 'C:\Packages\github-emu-provisioner\' -Force
$ghArgs = "-ExecutionPolicy Bypass -NoProfile -File C:\Packages\github-emu-provisioner\Request-GitHubProvisioning.ps1 -ApiBaseUrl $GitHubProvisioningApi -DeploymentId $DeploymentID -LabName $ODLID"
$ghAction = New-ScheduledTaskAction -Execute 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' -Argument $ghArgs
$ghPrincipal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName 'GitHubProvisioning' -Action $ghAction -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal $ghPrincipal -Force | Out-Null
# Start it now as well: the platform deletes the deployment record minutes after the lab deploys,
# often before the reboot completes, and the service reads the attendee from that record.
Start-ScheduledTask -TaskName 'GitHubProvisioning'

# Use the common function to install the required files for the cloudlabsagent service
CloudlabsManualAgent Install

# Installing Pre-requisites
InstallModernVmValidator

# FinOps hub logon task (Setup-FinOpsHub.ps1, downloaded next to this script by the extension).
# Starts at sign-in of the VM admin and every 30 minutes while signed in, until the hub is set up;
# it then reports Successful to the CloudLabs agent and unregisters itself.
Copy-Item "$PSScriptRoot\Setup-FinOpsHub.ps1" -Destination "C:\LabFiles\Setup-FinOpsHub.ps1" -Force

$User   = "$($env:ComputerName)\$vmAdminUsername"
$Action = New-ScheduledTaskAction -Execute "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-ExecutionPolicy Bypass -File C:\LabFiles\Setup-FinOpsHub.ps1"
$Triggers = @(
    (New-ScheduledTaskTrigger -AtLogOn -User $User),
    (New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(10) -RepetitionInterval (New-TimeSpan -Minutes 30) -RepetitionDuration (New-TimeSpan -Days 7))
)
$Settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable `
    -ExecutionTimeLimit (New-TimeSpan -Hours 12) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName "Setup-FinOpsHub" -Trigger $Triggers -Settings $Settings -User $User -Action $Action -RunLevel Highest -Force | Out-Null

# Enable Auto-Logon (once), so the logon task starts straight after the restart
$AutoLogonRegPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
Set-ItemProperty -Path $AutoLogonRegPath -Name "AutoAdminLogon"    -Value "1" -Type String
Set-ItemProperty -Path $AutoLogonRegPath -Name "DefaultUsername"   -Value $vmAdminUsername -Type String
Set-ItemProperty -Path $AutoLogonRegPath -Name "DefaultDomainName" -Value $env:ComputerName -Type String
Set-ItemProperty -Path $AutoLogonRegPath -Name "DefaultPassword"   -Value $adminPassword -Type String
Set-ItemProperty -Path $AutoLogonRegPath -Name "AutoLogonCount"    -Value "1" -Type DWord

# Use the cloudlabs common function to write the status to the validation status txt file.
# Setup-FinOpsHub.ps1 sets Successful (or Failed) when it finishes.
$Validstatus = "Pending"  ## Failed or Successful at the last step
$Validmessage = "Post Deployment is Pending"
CloudlabsManualAgent setStatus

Stop-Transcript
Restart-Computer -Force
