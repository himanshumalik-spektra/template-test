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
    $azuserobjectid,
    [string]
    $vmAdminUsername,
    [string]
    $trainerUserName,
    [string]
    $vmAdminPassword,
    [string]
    $trainerUserPassword,
    [string]
    $AppID,
    [string]
    $AppSecret
)

New-Item -ItemType Directory -Path "C:\WindowsAzure\Logs" -Force | Out-Null
Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append

# TLS 1.2 only (TLS 1.0 and TLS 1.1 removed)
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$adminUsername = "demouser"
[System.Environment]::SetEnvironmentVariable('DeploymentID', $DeploymentID, [System.EnvironmentVariableTarget]::Machine)

# Import common functions.
# Blob fileUris keep their folder below the container (cloudlabs-common\...); files from other hosts land flat. Probe both, then download as a last resort.
$path = (Get-Location).Path
$commonCandidates = @(
    (Join-Path $path "cloudlabs-common\cloudlabs-windows-functions.ps1"),
    (Join-Path $path "cloudlabs-windows-functions.ps1")
)
$commonscriptpath = $commonCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $commonscriptpath) {
    $commonscriptpath = Join-Path $path "cloudlabs-windows-functions.ps1"
    Invoke-WebRequest -UseBasicParsing -Uri "https://experienceazure.blob.core.windows.net/templates/cloudlabs-common/cloudlabs-windows-functions.ps1" -OutFile $commonscriptpath
}
. $commonscriptpath

#Use the common function to install the required files for cloudlabsagent service
CloudlabsManualAgent Install

# Run imported functions from cloudlabs-windows-functions.ps1
WindowsServerCommon
# InstallCloudLabsShadow is a no-op in the current library; Enable-CloudLabsEmbeddedShadow creates the trainer account
Enable-CloudLabsEmbeddedShadow $vmAdminUsername $trainerUserName $trainerUserPassword
CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID $azuserobjectid
InstallChocolatey

# Append the AppID and AppSecret assignments
Add-Content -Path "C:\LabFiles\AzureCreds.ps1" -Value "`$AppID = '$AppID'"
Add-Content -Path "C:\LabFiles\AzureCreds.ps1" -Value "`$AppSecret = '$AppSecret'"

Stop-Transcript
Restart-Computer -Force
