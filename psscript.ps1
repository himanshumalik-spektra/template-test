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
    $vmAdminPassword,

    [string]
    $trainerUserName,

    [string]
    $trainerUserPassword,

    # Setup-FinOpsHub.ps1 location, passed in by deploy-01.json (variable logonTaskScriptUrl)
    [string]
    $LogonTaskScriptUrl,

    # GitHub EMU provisioning service, passed in by deploy-01.json (variable gitHubProvisioningApi)
    [string]
    $GitHubProvisioningApi,

    # Request-GitHubProvisioning.ps1 location, passed in by deploy-01.json (variable gitHubProvisioningScriptUrl)
    [string]
    $GitHubProvisioningScriptUrl
)

Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append
[Net.ServicePointManager]::SecurityProtocol = "tls12, tls11, tls"

# Credentials file on the desktop
Function CreateCredFile($AzureUserName, $AzurePassword, $AzureTenantID, $AzureSubscriptionID, $DeploymentID)
{
    New-Item -ItemType directory -Path C:\LabFiles -Force | Out-Null

    $WebClient = New-Object System.Net.WebClient
    $WebClient.DownloadFile("https://experienceazure.blob.core.windows.net/templates/cloudlabs-common/AzureCreds.txt","C:\LabFiles\AzureCreds.txt")
    $WebClient.DownloadFile("https://experienceazure.blob.core.windows.net/templates/cloudlabs-common/AzureCreds.ps1","C:\LabFiles\AzureCreds.ps1")

    foreach ($file in "C:\LabFiles\AzureCreds.txt", "C:\LabFiles\AzureCreds.ps1")
    {
        (Get-Content -Path $file) |
            ForEach-Object {
                $_ -Replace "AzureUserNameValue", "$AzureUserName" `
                   -Replace "AzurePasswordValue", "$AzurePassword" `
                   -Replace "AzureTenantIDValue", "$AzureTenantID" `
                   -Replace "AzureSubscriptionIDValue", "$AzureSubscriptionID" `
                   -Replace "DeploymentIDValue", "$DeploymentID"
            } | Set-Content -Path $file
    }

    Copy-Item "C:\LabFiles\AzureCreds.txt" -Destination "C:\Users\Public\Desktop"
}
CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID

# GitHub EMU access for the attendee (same method as the CloudLabs GitHub labs).
# The VM holds no secret and names no attendee or tier: the provisioning service reads them from
# this lab's ARM deployment, using the VM's own managed-identity token (Reader on the resource
# group, granted in deploy-01.json). Runs as a SYSTEM startup task, retries until the Reader role
# has propagated, and exits at once on later boots. Writes GitHubUserName / GitHubSignIn to
# C:\LabFiles\AzureCreds.txt and the desktop copy, so it runs after CreateCredFile.
Function RegisterGitHubProvisioningTask
{
    $folder = "C:\Packages\github-emu-provisioner"
    New-Item -ItemType Directory -Path $folder -Force | Out-Null

    $WebClient = New-Object System.Net.WebClient
    $WebClient.DownloadFile($GitHubProvisioningScriptUrl, "$folder\Request-GitHubProvisioning.ps1")

    $ghArgs      = "-ExecutionPolicy Bypass -NoProfile -File $folder\Request-GitHubProvisioning.ps1 -ApiBaseUrl $GitHubProvisioningApi -DeploymentId $DeploymentID -LabName $ODLID"
    $ghAction    = New-ScheduledTaskAction -Execute "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument $ghArgs
    $ghPrincipal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName "GitHubProvisioning" -Action $ghAction -Trigger (New-ScheduledTaskTrigger -AtStartup) -Principal $ghPrincipal -Force | Out-Null

    # Start it now as well: the platform deletes the deployment record minutes after the lab
    # deploys, often before the reboot at the end of this script completes, and the service reads
    # the attendee from that record.
    Start-ScheduledTask -TaskName "GitHubProvisioning"
}
RegisterGitHubProvisioningTask

# Shadow (trainer) access
Function updateVMShadowFile
{
    $drivepath = "C:\Users\Public\Documents"
    (Get-Content -Path "$drivepath\Shadow.ps1") | ForEach-Object {$_ -Replace "vmAdminUsernameValue", "$vmAdminUsername"} | Set-Content -Path "$drivepath\Shadow.ps1"
    net user $trainerUserName $trainerUserPassword
}
updateVMShadowFile

# CloudLabs VM agent (validation)
Function RunModernVmValidator
{
    cmd.exe --% /c sc create "Spektra CloudLabs VM Agent" BinPath=C:\CloudLabs\Validator\VMAgent\Spektra.CloudLabs.VMAgent.exe start= auto
    cmd.exe --% /c sc start "Spektra CloudLabs VM Agent"
}
RunModernVmValidator

# Logon task: deploys the FinOps hub (Setup-FinOpsHub.ps1)
Function RegisterFinOpsHubLogonTask
{
    $WebClient = New-Object System.Net.WebClient
    $WebClient.DownloadFile($LogonTaskScriptUrl, "C:\LabFiles\Setup-FinOpsHub.ps1")

    $User   = "$($env:ComputerName)\$vmAdminUsername"
    $Action = New-ScheduledTaskAction -Execute "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-ExecutionPolicy Bypass -File C:\LabFiles\Setup-FinOpsHub.ps1"

    # Starts at sign-in, and again every 30 minutes while signed in, until the script succeeds
    # and unregisters the task. A copy that is already running is never started twice.
    $Triggers = @(
        (New-ScheduledTaskTrigger -AtLogOn -User $User),
        (New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(10) -RepetitionInterval (New-TimeSpan -Minutes 30) -RepetitionDuration (New-TimeSpan -Days 7))
    )
    $Settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable `
        -ExecutionTimeLimit (New-TimeSpan -Hours 12) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

    Register-ScheduledTask -TaskName "Setup-FinOpsHub" -Trigger $Triggers -Settings $Settings -User $User -Action $Action -RunLevel Highest -Force | Out-Null

    # Sign in once automatically after the restart, so the hub starts deploying before the attendee arrives
    $Winlogon = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
    Set-ItemProperty -Path $Winlogon -Name "AutoAdminLogon"    -Value "1" -Type String
    Set-ItemProperty -Path $Winlogon -Name "DefaultUserName"   -Value $vmAdminUsername -Type String
    Set-ItemProperty -Path $Winlogon -Name "DefaultDomainName" -Value $env:ComputerName -Type String
    Set-ItemProperty -Path $Winlogon -Name "DefaultPassword"   -Value $vmAdminPassword -Type String
    Set-ItemProperty -Path $Winlogon -Name "AutoLogonCount"    -Value 1 -Type DWord
}
RegisterFinOpsHubLogonTask

Stop-Transcript
Disable-ScheduledTask -TaskName "runuserdata"
Stop-ScheduledTask -TaskName "runuserdata"
Restart-Computer -Force
