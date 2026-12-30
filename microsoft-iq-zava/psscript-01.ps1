# Zava Retail: Microsoft IQ lab. Lab VM setup script. Runs once at first start, through the VM image's "runuserdata" task.
# Follows the CloudLabs Cowork lab. The learner's Azure password is never passed to, or saved on, this VM.
Param (
    [Parameter(Mandatory = $true)] [string] $AzureUserName,
    [string] $AzureTenantID,
    [string] $AzureSubscriptionID,
    [string] $ODLID,
    [string] $DeploymentID,
    [string] $vmAdminUsername,
    [string] $trainerUserName,
    [string] $trainerUserPassword,
    [Parameter(Mandatory = $true)] [string] $FilesUrl
)
Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'
$labFiles = 'C:\LabFiles'

function Get-File([string]$Url, [string]$Path) {
    for ($i = 1; ; $i++) {
        try { Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing -ErrorAction Stop; return }
        catch { if ($i -ge 5) { throw "Could not download $Url. $($_.Exception.Message)" }; Start-Sleep -Seconds 15 }
    }
}
function Invoke-Step([string]$Name, [scriptblock]$Code) {
    # One failed step is written to the log and does not stop the others.
    try { & $Code; Write-Output "OK: $Name" } catch { Write-Output "FAILED: $Name. $($_.Exception.Message)" }
}

New-Item -ItemType Directory -Path $labFiles -Force | Out-Null

# Lab files come first because every lab needs them.
Invoke-Step 'Lab files' {
    $zip = Join-Path $env:TEMP 'labfiles.zip'
    Get-File $FilesUrl $zip
    Expand-Archive -Path $zip -DestinationPath $labFiles -Force
    Remove-Item -Path $zip -Force
    if (-not (Test-Path "$labFiles\Lab 1\1 - Email prompt.txt")) { throw 'The zip was extracted but Lab 1 is missing.' }
}

Invoke-Step 'Common functions' {
    $common = Join-Path $env:TEMP 'cloudlabs-windows-functions.ps1'
    Get-File 'https://experienceazure.blob.core.windows.net/templates/cloudlabs-common/cloudlabs-windows-functions.ps1' $common
    . $common
    # The common function keeps its old password position. It is left empty here on purpose.
    CreateCredFile $AzureUserName '' $AzureTenantID $AzureSubscriptionID $DeploymentID
}

Invoke-Step 'Desktop shortcuts' {
    $links = [ordered]@{ 'Azure portal' = 'https://portal.azure.com'; 'Microsoft 365 Copilot' = 'https://m365.cloud.microsoft'; 'Outlook' = 'https://outlook.office.com'; 'Microsoft Fabric' = 'https://app.fabric.microsoft.com'; 'Microsoft Foundry' = 'https://ai.azure.com' }
    foreach ($name in $links.Keys) { Set-Content -Path "C:\Users\Public\Desktop\$name.url" -Value "[InternetShortcut]`r`nURL=$($links[$name])" -Encoding ASCII }
}

Invoke-Step 'Instructor account' {
    $shadow = 'C:\Users\Public\Documents\Shadow.ps1'
    if (Test-Path $shadow) { (Get-Content $shadow) -replace 'vmAdminUsernameValue', $vmAdminUsername | Set-Content $shadow }
    net user $trainerUserName $trainerUserPassword | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "The account $trainerUserName could not be updated." }
}

Invoke-Step 'CloudLabs VM agent' {
    $agent = 'Spektra CloudLabs VM Agent'
    if (-not (Get-Service -Name $agent -ErrorAction SilentlyContinue)) { New-Service -Name $agent -BinaryPathName 'C:\CloudLabs\Validator\VMAgent\Spektra.CloudLabs.VMAgent.exe' -StartupType Automatic | Out-Null }
    Start-Service -Name $agent
}

Stop-Transcript
Disable-ScheduledTask -TaskName 'runuserdata'
Stop-ScheduledTask -TaskName 'runuserdata'
