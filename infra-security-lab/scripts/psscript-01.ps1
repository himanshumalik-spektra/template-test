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
    $vmAdminPassword,
    [String]
    $trainerUserName,
    [string]
    $trainerUserPassword,
    [string]
    $JumpVMName,
    [string]
    $AppID,
    [string]
    $AppSecret,
    [string]
    $Location,
    [string]
    $ResourceGroupName = "FirewallVM-rg"
)

New-Item -ItemType Directory -Path "C:\WindowsAzure\Logs" -Force | Out-Null
Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append

# TLS 1.2 only (SSL3, TLS 1.0 and TLS 1.1 removed)
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$adminUsername = "demouser"

# Rebuild PATH from the registry (refreshenv needs the choco profile, which a SYSTEM/CSE shell does not load)
function Update-PathFromRegistry {
    $env:Path = [System.Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [System.Environment]::GetEnvironmentVariable('Path', 'User')
}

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

#SetEnvironmentVariable
[System.Environment]::SetEnvironmentVariable('DEPLOYMENT_ID', $DeploymentID, [System.EnvironmentVariableTarget]::Machine)
[System.Environment]::SetEnvironmentVariable('DEPLOYMENT_ID', $DeploymentID, [System.EnvironmentVariableTarget]::User)

# Run imported functions from cloudlabs-windows-functions.ps1
CloudLabsManualAgent Install
WindowsServerCommon
InstallAzPowerShellModule
InstallChocolatey
CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID
Enable-CloudLabsEmbeddedShadow $vmAdminUsername $trainerUserName $trainerUserPassword

# Append the AppID and AppSecret assignments
Add-Content -Path "C:\LabFiles\AzureCreds.ps1" -Value "`$AppID = '$AppID'"
Add-Content -Path "C:\LabFiles\AzureCreds.ps1" -Value "`$AppSecret = '$AppSecret'"

#NuGet Package installation
Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Verbose
dotnet nuget add source https://api.nuget.org/v3/index.json -n nuget.org

# Installing az modules
Install-Module Az -Force
Import-Module Az

# Install Azure CLI (no version pin: 2.54.0 predates the Key Vault 2026-02-01 API) and Az PowerShell
if (Get-Command Install-ChocoPackage -ErrorAction SilentlyContinue) {
    Install-ChocoPackage -PackageName azure-cli | Out-Null
    Install-ChocoPackage -PackageName az.powershell | Out-Null
}
else {
    choco install azure-cli -y --no-progress
    choco install az.powershell -y --no-progress
}

Update-PathFromRegistry

#IIS
Install-WindowsFeature -Name "web-server" `
                       -IncludeManagementTools `
                       -IncludeAllSubFeature

#Download and Unpack the Website
$zipDownload = "https://experienceazure.blob.core.windows.net/templates/infra-security-lab/WebApp.zip"
$downloadedFile = "C:\ContosoInsuranceIIS.zip"
$inetpubFolder = "C:\inetpub\wwwroot"
Invoke-WebRequest -UseBasicParsing -Uri $zipDownload -OutFile $downloadedFile
Add-Type -assembly "system.io.compression.filesystem"
[io.compression.zipfile]::ExtractToDirectory($downloadedFile, $inetpubFolder)

$srvname = $JumpVMName
$storyText = "Contoso Insurance (CI), headquartered in Miami, provides insurance solutions across North America. Its products include accident and health insurance, life insurance, travel, home, and auto coverage. <br> <br> Contoso insures that they have the right breadth and depth of continuity protection.  Contoso will evenly distribute the load across the backend servers to serve the request in time. Based on the demand, contoso will scale the application and create highly available services to handle the requests efficiently. <br> <br> In case of a lights-out event, they will be able to control the systems failover with zero downtime."

# Each page is read and written back to itself ($Location now comes from the template)
foreach ($page in @("C:\inetpub\wwwroot\Home.html", "C:\inetpub\wwwroot\index.html")) {
    if (Test-Path $page) {
        (Get-Content -Path $page) |
            ForEach-Object { $_ -Replace "computernamevalue", "$srvname" } |
            ForEach-Object { $_ -Replace "azureregionvalue", "$Location" } |
            ForEach-Object { $_ -Replace "Sample text. replace the text with some story line", $storyText } |
            Set-Content -Path $page
    }
}

Update-PathFromRegistry

# Activating Defender

# Variable Declaration
$TenantID = $AzureTenantID
$passwd = ConvertTo-SecureString $AppSecret -AsPlainText -Force
$cred = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $AppID, $passwd

# Azure Login
Connect-AzAccount -ServicePrincipal -Credential $cred -Tenant $TenantID -Subscription $AzureSubscriptionID | Out-Null
Select-AzSubscription -SubscriptionId $AzureSubscriptionID | Out-Null

# Workspace
$workspaceName = (Get-AzOperationalInsightsWorkspace -ResourceGroupName $ResourceGroupName | Select-Object -First 1).Name

# Defender plans (each plan in its own try/catch so one deprecated or unavailable plan does not stop the rest)
$plans = @(
  "VirtualMachines","SqlServers","AppServices","StorageAccounts",
  "SqlServerVirtualMachines","KeyVaults","OpenSourceRelationalDatabases",
  "Containers","Dns","Arm"
)
foreach ($plan in $plans) {
    try {
        Set-AzSecurityPricing -Name $plan -PricingTier Standard -ErrorAction Stop | Out-Null
        Write-Output "Defender plan $plan set to Standard"
    }
    catch {
        Write-Output "Defender plan $plan could not be set: $($_.Exception.Message)"
    }
}

# Workspace setting
$scope = "/subscriptions/$AzureSubscriptionID"
$Id = "/subscriptions/$AzureSubscriptionID/resourceGroups/$ResourceGroupName/providers/Microsoft.OperationalInsights/workspaces/$workspaceName"
try {
    Set-AzSecurityWorkspaceSetting -Name "default" -Scope $scope -WorkspaceId $Id -ErrorAction Stop | Out-Null
}
catch {
    Write-Output "Security workspace setting failed: $($_.Exception.Message)"
}

# Microsoft cloud security benchmark (formerly Azure Security Benchmark).
# Looked up by its fixed definition ID: the display name changed, and Az.Resources 7+ no longer exposes .Properties.displayName.
$mcsbId = "/providers/Microsoft.Authorization/policySetDefinitions/1f3afdf9-d0c9-4c3d-847f-89da613e70a8"
try {
    $policy = Get-AzPolicySetDefinition -Id $mcsbId -ErrorAction Stop
    $existing = Get-AzPolicyAssignment -Scope $scope -ErrorAction SilentlyContinue |
        Where-Object { $_.PolicyDefinitionId -eq $mcsbId -or $_.Properties.PolicyDefinitionId -eq $mcsbId }
    if ($existing) {
        Write-Output "Microsoft cloud security benchmark is already assigned at $scope"
    }
    else {
        New-AzPolicyAssignment -Name "ASC Default $AzureSubscriptionID" -DisplayName "Defender for Cloud Default $AzureSubscriptionID" -PolicySetDefinition $policy -Scope $scope -ErrorAction Stop | Out-Null
        Write-Output "Microsoft cloud security benchmark assigned at $scope"
    }
}
catch {
    Write-Output "Microsoft cloud security benchmark assignment failed: $($_.Exception.Message)"
}

Get-AzSecurityPricing

Stop-Transcript
Restart-Computer -Force
