<#
.SYNOPSIS
    CloudLabs logon task: deploys this learner's own FinOps hub (FinOps toolkit v12 or later)
    with Azure Data Explorer, and grants the learner Database Viewer on the hub databases.

.NOTES
    - Registered by psscript-01.ps1 as the "Setup-FinOpsHub" task (Windows PowerShell 5.1).
      Triggers: at sign-in of the VM admin, and every 30 minutes while signed in.
    - Reads $AzureUserName, $AzureTenantID, $AzureSubscriptionID and $DeploymentID from
      C:\LabFiles\AzureCreds.ps1 (written by psscript-01.ps1).
    - Signs in to Azure with the VM's system-assigned managed identity (no App ID or secret).
      deploy-01.json gives that identity Owner on the lab subscription; this script removes
      that role assignment once the hub is set up ($RemoveIdentityAccessWhenDone).
    - No cost data is ingested; the hub is deployed empty.

    Retries (every step is safe to repeat):
      1. Step level : each step retries with increasing waits (Invoke-WithRetry).
      2. Run level  : if a step runs out of retries, the whole run starts again after
                      $RunRetryDelayMinutes, up to $MaxRunAttempts runs. A hub deployment that
                      already succeeded is reused, not redeployed.
      3. Task level : the task stays registered until setup succeeds, and starts again at the
                      next sign-in or 30-minute trigger. Only one copy runs at a time.
      Errors that a retry cannot fix (marked PERMANENT) stop the retries and remove the task.

    - CloudLabs deployment status: psscript-01.ps1 sets "Pending" (CloudlabsManualAgent setStatus);
      this script sets "Successful" when the hub is ready, or "Failed" on an error retrying cannot fix.
    - Status:  C:\Users\Public\Desktop\FinOpsHub.txt (progress, then cluster URI and database names)
    - Log:     C:\WindowsAzure\Logs\CloudLabsLogonTask-FinOpsHub.txt
    - Done:    C:\LabFiles\FinOpsHub.done (then the task unregisters itself)
#>
Param (
    # Empty = the lab resource group whose name contains the DeploymentID
    # (or a new "finops-hub-<DeploymentID>" group if there is none).
    [string] $ResourceGroupName = "",

    # Empty = the resource group's region (or eastus for a new group).
    [string] $Location = "",

    [string] $HubName = "finops-hub",

    # Globally unique, 4-22 lowercase letters/digits. Empty = "finops<DeploymentID>".
    [string] $DataExplorerName = "",

    # Empty = template default (Dev(No SLA)_Standard_D11_v2, Basic tier, 1 node).
    [string] $DataExplorerSkuName = "",

    # "latest" or a release such as "12.0".
    [string] $ToolkitVersion = "latest",

    [int]    $MinimumMajorVersion = 12,

    # Remove the VM identity's Owner role on the subscription after a successful setup.
    [bool]   $RemoveIdentityAccessWhenDone = $true,

    # Whole-run retries within one start of the task.
    [int]    $MaxRunAttempts = 6,
    [int]    $RunRetryDelayMinutes = 10,

    [string] $TaskName = "Setup-FinOpsHub"
)

$ErrorActionPreference = "Stop"
$ProgressPreference    = "SilentlyContinue"

$LabFiles   = "C:\LabFiles"
$WorkDir    = Join-Path $LabFiles "FinOpsHub"
$DoneMarker = Join-Path $LabFiles "FinOpsHub.done"
$Summary    = "C:\Users\Public\Desktop\FinOpsHub.txt"
$LogFile    = "C:\WindowsAzure\Logs\CloudLabsLogonTask-FinOpsHub.txt"
$Permanent  = "PERMANENT: "    # prefix for errors that retrying cannot fix

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# =============================================================================================
# Helpers
# =============================================================================================
function Set-Status([string] $Text)
{
    try { Set-Content -Path $Summary -Value $Text -Encoding UTF8 } catch { }
}

function Write-Step([string] $Message)
{
    Write-Host ""
    Write-Host ("[{0:HH:mm:ss}] {1}" -f (Get-Date), $Message) -ForegroundColor Cyan
    Set-Status ("FinOps hub setup is IN PROGRESS (usually 20-40 minutes).`r`n`r`nCurrent step: {0}`r`nUpdated     : {1:yyyy-MM-dd HH:mm:ss}" -f $Message, (Get-Date))
}

# Reports the lab's deployment status to the CloudLabs agent. Same files as SetDeploymentStatus /
# "CloudlabsManualAgent setStatus" in cloudlabs-windows-functions.ps1 (that file is not on this path).
function Set-CloudLabsDeploymentStatus([string] $Status, [string] $Message)
{
    $sample = "C:\WindowsAzure\Logs\status-sample.txt"
    if (-not (Test-Path $sample)) { Write-Warning "$sample not found; deployment status not reported."; return }
    try
    {
        # The file is JSON: keep the message to one line without quotes or backslashes.
        $Message = ($Message -replace '[\r\n]+', ' ' -replace '["\\]', "'").Trim()
        if ($Message.Length -gt 400) { $Message = $Message.Substring(0, 400) }
        $text = (Get-Content -Path $sample -Raw).Replace("ReplaceStatus", $Status).Replace("ReplaceMessage", $Message)
        Set-Content -Path "C:\WindowsAzure\Logs\validationstatus.txt" -Value $text
        Write-Host "  CloudLabs deployment status: $Status"
    }
    catch { Write-Warning "Could not write the deployment status: $($_.Exception.Message)" }
}

function Remove-SetupTask
{
    try { Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop } catch { }
}

# Runs $ScriptBlock and returns its output. On failure waits and tries again, doubling the wait
# each time up to $MaxDelaySeconds. Errors starting with $Permanent are not retried.
function Invoke-WithRetry
{
    param(
        [Parameter(Mandatory)] [string]      $Name,
        [Parameter(Mandatory)] [scriptblock] $ScriptBlock,
        [int] $MaxAttempts     = 5,
        [int] $DelaySeconds    = 30,
        [int] $MaxDelaySeconds = 300
    )

    $delay = $DelaySeconds
    for ($attempt = 1; ; $attempt++)
    {
        try
        {
            return & $ScriptBlock
        }
        catch
        {
            $message = $_.Exception.Message
            if ($message.StartsWith($Permanent) -or $attempt -ge $MaxAttempts) { throw }
            Write-Warning ("{0}: attempt {1} of {2} failed: {3} Retrying in {4}s." -f $Name, $attempt, $MaxAttempts, $message, $delay)
            Start-Sleep -Seconds $delay
            $delay = [Math]::Min($delay * 2, $MaxDelaySeconds)
        }
    }
}

# =============================================================================================
# One full setup run. Every step can be repeated safely.
# =============================================================================================
function Invoke-FinOpsHubSetup
{
    # -----------------------------------------------------------------------------------------
    # 1. Lab credentials (psscript-01.ps1 may still be writing them)
    # -----------------------------------------------------------------------------------------
    Write-Step "Reading lab credentials"
    $creds = @(Invoke-WithRetry -Name "Read AzureCreds.ps1" -MaxAttempts 20 -DelaySeconds 30 -MaxDelaySeconds 30 -ScriptBlock {
        $file = Join-Path $LabFiles "AzureCreds.ps1"
        if (-not (Test-Path $file)) { throw "$file does not exist yet." }
        . $file
        $values = @{}
        foreach ($v in "AzureUserName", "AzureTenantID", "AzureSubscriptionID", "DeploymentID")
        {
            $value = Get-Variable -Name $v -ValueOnly -ErrorAction SilentlyContinue
            if (-not $value) { throw "AzureCreds.ps1 does not set `$$v yet." }
            $values[$v] = [string]$value
        }
        $values
    })[-1]
    $AzureUserName       = $creds.AzureUserName
    $AzureTenantID       = $creds.AzureTenantID
    $AzureSubscriptionID = $creds.AzureSubscriptionID
    $DeploymentID        = $creds.DeploymentID

    # -----------------------------------------------------------------------------------------
    # 2. PowerShell modules (installed only when missing or too old)
    # -----------------------------------------------------------------------------------------
    Write-Step "Checking PowerShell modules"
    Invoke-WithRetry -Name "Install modules" -MaxAttempts 5 -DelaySeconds 30 -ScriptBlock {
        if (-not (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue | Where-Object { $_.Version -ge [version]"2.8.5.201" }))
        {
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope AllUsers | Out-Null
        }
        Set-PSRepository -Name PSGallery -InstallationPolicy Trusted

        $modules = [ordered]@{ "Az.Accounts" = "2.13.0"; "Az.Resources" = "6.0.0" }
        foreach ($m in $modules.Keys)
        {
            if (-not (Get-Module -ListAvailable -Name $m | Where-Object { $_.Version -ge [version]$modules[$m] }))
            {
                Write-Host "  Installing $m"
                Install-Module -Name $m -Repository PSGallery -Scope AllUsers -Force -AllowClobber
            }
            Import-Module -Name $m -MinimumVersion $modules[$m] -Force -Global
        }
    } | Out-Null

    # -----------------------------------------------------------------------------------------
    # 3. Sign in with the VM's managed identity
    #    Its role assignment from deploy-01.json can take several minutes to take effect.
    # -----------------------------------------------------------------------------------------
    Write-Step "Signing in to Azure with the VM's managed identity"
    Invoke-WithRetry -Name "Sign in" -MaxAttempts 40 -DelaySeconds 30 -MaxDelaySeconds 30 -ScriptBlock {
        Connect-AzAccount -Identity -Tenant $AzureTenantID -WarningAction SilentlyContinue | Out-Null
        Set-AzContext -Subscription $AzureSubscriptionID | Out-Null
    } | Out-Null

    # Object ID of the managed identity, read from its own token (to remove its access at the end)
    $identityObjectId = @(Invoke-WithRetry -Name "Read managed identity" -MaxAttempts 10 -DelaySeconds 15 -ScriptBlock {
        $imds = Invoke-RestMethod -Headers @{ Metadata = "true" } -UseBasicParsing `
            -Uri "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://management.azure.com/"
        $claims = $imds.access_token.Split(".")[1].Replace("-", "+").Replace("_", "/")
        switch ($claims.Length % 4) { 2 { $claims += "==" } 3 { $claims += "=" } }
        $oid = ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($claims)) | ConvertFrom-Json).oid
        if (-not $oid) { throw "No object ID in the managed identity token." }
        $oid
    })[-1]
    Write-Host "  Managed identity object ID: $identityObjectId"

    # -----------------------------------------------------------------------------------------
    # 4. Resource providers the hub needs (registration is asynchronous)
    # -----------------------------------------------------------------------------------------
    Write-Step "Registering resource providers"
    $providers = @(
        "Microsoft.CostManagementExports",
        "Microsoft.EventGrid",
        "Microsoft.Kusto",
        "Microsoft.DataFactory",
        "Microsoft.Storage",
        "Microsoft.KeyVault",
        "Microsoft.ManagedIdentity",
        "Microsoft.ContainerInstance",
        "Microsoft.Network"
    )
    Invoke-WithRetry -Name "Register providers" -MaxAttempts 5 -DelaySeconds 30 -ScriptBlock {
        foreach ($p in $providers)
        {
            if ((Get-AzResourceProvider -ProviderNamespace $p | Select-Object -First 1).RegistrationState -ne "Registered")
            {
                Register-AzResourceProvider -ProviderNamespace $p | Out-Null
            }
        }
    } | Out-Null

    Invoke-WithRetry -Name "Wait for providers" -MaxAttempts 60 -DelaySeconds 20 -MaxDelaySeconds 20 -ScriptBlock {
        $pending = @($providers | Where-Object {
            (Get-AzResourceProvider -ProviderNamespace $_ | Select-Object -First 1).RegistrationState -ne "Registered"
        })
        if ($pending.Count -gt 0) { throw "Still registering: $($pending -join ', ')." }
    } | Out-Null

    # -----------------------------------------------------------------------------------------
    # 5. Resource group, region and names
    # -----------------------------------------------------------------------------------------
    Write-Step "Choosing the resource group"
    $target = @(Invoke-WithRetry -Name "Resource group" -MaxAttempts 5 -DelaySeconds 30 -ScriptBlock {
        $rgName = $ResourceGroupName
        $region = $Location
        $rg     = $null
        if ($rgName)
        {
            $rg = Get-AzResourceGroup -Name $rgName -ErrorAction SilentlyContinue
        }
        else
        {
            $rg = Get-AzResourceGroup | Where-Object { $_.ResourceGroupName -like "*$DeploymentID*" } | Select-Object -First 1
            if (-not $rg) { $rgName = "finops-hub-$DeploymentID" }
        }

        if ($rg)
        {
            $rgName = $rg.ResourceGroupName
            if (-not $region) { $region = $rg.Location }
        }
        else
        {
            if (-not $region) { $region = "eastus" }
            New-AzResourceGroup -Name $rgName -Location $region -Force | Out-Null
        }
        @{ Name = $rgName; Location = $region }
    })[-1]
    $rgName = $target.Name
    $region = $target.Location

    $adxName = $DataExplorerName
    if (-not $adxName) { $adxName = ("finops" + $DeploymentID).ToLower() -replace "[^a-z0-9]", "" }
    if ($adxName.Length -gt 22) { $adxName = $adxName.Substring(0, 22) }

    Write-Host "  Resource group : $rgName"
    Write-Host "  Region         : $region"
    Write-Host "  Hub name       : $HubName"
    Write-Host "  Data Explorer  : $adxName"

    # -----------------------------------------------------------------------------------------
    # 6. Reuse an earlier successful hub deployment; wait if one is still running
    # -----------------------------------------------------------------------------------------
    Write-Step "Checking for an earlier hub deployment"
    $deployment = @(Invoke-WithRetry -Name "Earlier deployments" -MaxAttempts 120 -DelaySeconds 60 -MaxDelaySeconds 60 -ScriptBlock {
        $earlier = @(Get-AzResourceGroupDeployment -ResourceGroupName $rgName |
            Where-Object { $_.DeploymentName -like "finops-hub-*" } |
            Sort-Object Timestamp -Descending)
        $running = @($earlier | Where-Object { $_.ProvisioningState -in "Running", "Accepted", "Creating", "Updating" })
        if ($running.Count -gt 0) { throw "Deployment $($running[0].DeploymentName) is still $($running[0].ProvisioningState)." }
        $earlier | Where-Object { $_.ProvisioningState -eq "Succeeded" } | Select-Object -First 1
    }) | Where-Object { $_ } | Select-Object -Last 1

    $releaseTag = ""
    if ($deployment)
    {
        Write-Host "  Reusing successful deployment $($deployment.DeploymentName)"
        if ($deployment.DeploymentName -match "^finops-hub-(.+)-\d{14}$") { $releaseTag = $Matches[1] }
    }
    else
    {
        # -------------------------------------------------------------------------------------
        # 7. FinOps hub template from the FinOps toolkit GitHub release (v12 or later)
        # -------------------------------------------------------------------------------------
        Write-Step "Downloading the FinOps hub template ($ToolkitVersion)"
        $template = @(Invoke-WithRetry -Name "Download template" -MaxAttempts 6 -DelaySeconds 60 -ScriptBlock {
            $headers = @{ "User-Agent" = "cloudlabs-finops-setup"; "Accept" = "application/vnd.github+json" }
            if ($ToolkitVersion -eq "latest")
            {
                $releaseApi = "https://api.github.com/repos/microsoft/finops-toolkit/releases/latest"
            }
            else
            {
                $releaseApi = "https://api.github.com/repos/microsoft/finops-toolkit/releases/tags/v$($ToolkitVersion.TrimStart('v'))"
            }
            $release = Invoke-RestMethod -Uri $releaseApi -Headers $headers -UseBasicParsing

            $major = -1
            if ($release.tag_name -match "(\d+)") { $major = [int]$Matches[1] }
            if ($major -lt $MinimumMajorVersion)
            {
                throw "${Permanent}FinOps toolkit release $($release.tag_name) is older than v$MinimumMajorVersion."
            }

            Write-Host "  Release assets : $(($release.assets.name) -join ', ')"

            # A release has several finops-hub*.zip assets (e.g. finops-hub-copilot-studio.zip is not
            # the hub template). Try each one, versioned names (finops-hub-v12.0.zip) first, then the
            # shortest names, until one contains the hub template.
            $candidates = @($release.assets |
                Where-Object { $_.name -match "^finops-hub.*\.zip$" } |
                Sort-Object @{ Expression = { if ($_.name -match "^finops-hub-v?\d") { 0 } else { 1 } } },
                            @{ Expression = { $_.name.Length } })
            if ($candidates.Count -eq 0)
            {
                throw "${Permanent}No finops-hub*.zip asset in release $($release.tag_name). Assets: $(($release.assets.name) -join ', ')"
            }

            $file = $null
            foreach ($asset in $candidates)
            {
                Write-Host "  Checking $($asset.name)"
                $zipPath     = Join-Path $WorkDir $asset.name
                $extractPath = Join-Path $WorkDir ([IO.Path]::GetFileNameWithoutExtension($asset.name))
                Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zipPath -UseBasicParsing
                if (Test-Path $extractPath) { Remove-Item $extractPath -Recurse -Force }
                Expand-Archive -Path $zipPath -DestinationPath $extractPath -Force

                # Prefer the compiled ARM template (has a "hubName" parameter); fall back to main.bicep.
                $file = Get-ChildItem -Path $extractPath -Recurse -Filter *.json |
                    Where-Object {
                        ((Get-Content $_.FullName -TotalCount 5 | Out-String) -match "deploymentTemplate\.json") -and
                        (Select-String -Path $_.FullName -Pattern '"hubName"' -SimpleMatch -Quiet)
                    } |
                    Sort-Object @{ Expression = { $_.FullName.Split('\').Count } },
                                @{ Expression = { if ($_.Name -in "azuredeploy.json", "main.json") { 0 } else { 1 } } } |
                    Select-Object -First 1
                if (-not $file)
                {
                    $file = Get-ChildItem -Path $extractPath -Recurse -Filter main.bicep |
                        Where-Object { Select-String -Path $_.FullName -Pattern "hubName" -SimpleMatch -Quiet } |
                        Sort-Object @{ Expression = { $_.FullName.Split('\').Count } } | Select-Object -First 1
                }
                if ($file) { Write-Host "  Hub template found in $($asset.name)"; break }
                Write-Host "  No hub template in $($asset.name); trying the next asset"
            }
            if (-not $file)
            {
                throw "${Permanent}No hub template (ARM JSON or main.bicep) in any finops-hub*.zip asset of release $($release.tag_name): $(($candidates.name) -join ', ')"
            }

            if ($file.Extension -eq ".bicep" -and -not (Get-Command bicep -ErrorAction SilentlyContinue))
            {
                Write-Host "  Installing the Bicep CLI"
                $bicepDir = Join-Path $LabFiles "bicep"
                New-Item -ItemType Directory -Path $bicepDir -Force | Out-Null
                Invoke-WebRequest -Uri "https://github.com/Azure/bicep/releases/latest/download/bicep-win-x64.exe" -OutFile (Join-Path $bicepDir "bicep.exe") -UseBasicParsing
                $env:PATH = "$bicepDir;$env:PATH"
            }
            @{ Path = $file.FullName; Tag = [string]$release.tag_name }
        })[-1]
        $releaseTag = $template.Tag
        Write-Host "  Release        : $releaseTag"
        Write-Host "  Template       : $($template.Path)"

        # -------------------------------------------------------------------------------------
        # 8. Deploy the hub with Data Explorer
        # -------------------------------------------------------------------------------------
        Write-Step "Deploying the FinOps hub with Azure Data Explorer (this is the long step)"
        $templateParams = @{
            hubName          = $HubName
            location         = $region
            dataExplorerName = $adxName
        }
        if ($DataExplorerSkuName) { $templateParams.dataExplorerSkuName = $DataExplorerSkuName }
        $tagForName = $releaseTag -replace "[^A-Za-z0-9._-]", ""

        $deployment = @(Invoke-WithRetry -Name "Deploy hub" -MaxAttempts 3 -DelaySeconds 120 -MaxDelaySeconds 300 -ScriptBlock {
            $result = New-AzResourceGroupDeployment `
                -Name ("finops-hub-{0}-{1:yyyyMMddHHmmss}" -f $tagForName, (Get-Date)) `
                -ResourceGroupName $rgName `
                -TemplateFile $template.Path `
                -TemplateParameterObject $templateParams
            if ($result.ProvisioningState -ne "Succeeded") { throw "Deployment finished in state $($result.ProvisioningState)." }
            $result
        }) | Where-Object { $_ } | Select-Object -Last 1
    }

    function Get-Output([string] $Name)
    {
        $key = $deployment.Outputs.Keys | Where-Object { $_ -ieq $Name } | Select-Object -First 1
        if ($key) { return [string]$deployment.Outputs[$key].Value }
        return ""
    }

    $clusterId       = Get-Output "clusterId"
    $clusterUri      = Get-Output "clusterUri"
    $hubDbName       = Get-Output "hubDbName"
    $ingestionDbName = Get-Output "ingestionDbName"
    $storageName     = Get-Output "storageAccountName"
    if (-not $hubDbName)       { $hubDbName = "Hub" }
    if (-not $ingestionDbName) { $ingestionDbName = "Ingestion" }
    if (-not $clusterId -or -not $clusterUri) { throw "The hub deployment did not return a Data Explorer cluster (clusterId/clusterUri outputs are empty)." }

    # -----------------------------------------------------------------------------------------
    # 9. Check the Hub and Ingestion databases exist
    # -----------------------------------------------------------------------------------------
    Write-Step "Checking the Data Explorer databases"
    foreach ($db in $hubDbName, $ingestionDbName)
    {
        Invoke-WithRetry -Name "Database $db" -MaxAttempts 10 -DelaySeconds 30 -MaxDelaySeconds 120 -ScriptBlock {
            $response = Invoke-AzRestMethod -Method GET -Path "$clusterId/databases/$db`?api-version=2023-08-15"
            if ($response.StatusCode -ne 200) { throw "Database '$db' not found on $adxName ($($response.StatusCode))." }
        } | Out-Null
        Write-Host "  $db found"
    }

    # -----------------------------------------------------------------------------------------
    # 10. Database Viewer for the learner on both databases
    #     Retries for up to about 1.5 hours, e.g. while the user is still being created in Entra ID.
    # -----------------------------------------------------------------------------------------
    Write-Step "Granting Database Viewer to $AzureUserName"
    foreach ($db in $hubDbName, $ingestionDbName)
    {
        Invoke-WithRetry -Name "Viewer on $db" -MaxAttempts 20 -DelaySeconds 60 -MaxDelaySeconds 300 -ScriptBlock {
            $body = @{
                properties = @{
                    principalId   = $AzureUserName
                    principalType = "User"
                    role          = "Viewer"
                    tenantId      = $AzureTenantID
                }
            } | ConvertTo-Json -Depth 5

            $response = Invoke-AzRestMethod -Method PUT `
                -Path "$clusterId/databases/$db/principalAssignments/labuser-viewer?api-version=2023-08-15" `
                -Payload $body
            if ($response.StatusCode -ge 300) { throw "Viewer assignment on '$db' failed ($($response.StatusCode)): $($response.Content)" }
        } | Out-Null
        Write-Host "  Viewer on $db"
    }

    # -----------------------------------------------------------------------------------------
    # 11. Details for the learner
    # -----------------------------------------------------------------------------------------
    Write-Step "Writing the hub details"
    $details = @"
FinOps hub is READY (FinOps toolkit $releaseTag)
==============================================
Data Explorer cluster URI : $clusterUri
Hub database              : $hubDbName
Ingestion database        : $ingestionDbName
Resource group            : $rgName
Region                    : $region
Storage account           : $storageName
Database Viewer granted to: $AzureUserName
"@

    # -----------------------------------------------------------------------------------------
    # 12. Remove the managed identity's access, so the VM keeps no access to the subscription.
    #     Last Azure step: after it, this identity can no longer sign in to the subscription.
    # -----------------------------------------------------------------------------------------
    if ($RemoveIdentityAccessWhenDone)
    {
        Write-Step "Removing the managed identity's access to the subscription"
        try
        {
            Invoke-WithRetry -Name "Remove identity access" -MaxAttempts 5 -DelaySeconds 30 -ScriptBlock {
                $subScope = "/subscriptions/$AzureSubscriptionID"
                $list = Invoke-AzRestMethod -Method GET `
                    -Path "$subScope/providers/Microsoft.Authorization/roleAssignments?api-version=2022-04-01&`$filter=principalId eq '$identityObjectId'"
                if ($list.StatusCode -ne 200) { throw "Listing role assignments failed ($($list.StatusCode)): $($list.Content)" }

                foreach ($ra in ($list.Content | ConvertFrom-Json).value | Where-Object { $_.properties.scope -eq $subScope })
                {
                    $del = Invoke-AzRestMethod -Method DELETE -Path "$($ra.id)?api-version=2022-04-01"
                    if ($del.StatusCode -ge 300) { throw "Deleting $($ra.id) failed ($($del.StatusCode)): $($del.Content)" }
                    Write-Host "  Removed role assignment $($ra.name)"
                }
            } | Out-Null
        }
        catch
        {
            # The hub is ready; do not fail the setup over this, but record it.
            Write-Warning "Could not remove the managed identity's role assignment: $($_.Exception.Message)"
        }
    }

    Set-Status $details
    Set-Content -Path $DoneMarker -Value (Get-Date -Format o)
    Write-Step "FinOps hub setup complete. Cluster: $clusterUri"
    Set-Status $details    # Write-Step overwrote it with the progress text
}

# =============================================================================================
# Main
# =============================================================================================

# Only one copy at a time (sign-in and the 30-minute trigger can overlap).
$mutex   = New-Object System.Threading.Mutex($false, "Global\CloudLabs-Setup-FinOpsHub")
$hasLock = $false
try { $hasLock = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $hasLock = $true }
if (-not $hasLock)
{
    Write-Host "FinOps hub setup is already running in another window. Exiting."
    return
}

New-Item -ItemType Directory -Path $LabFiles, $WorkDir, (Split-Path $LogFile) -Force | Out-Null
Start-Transcript -Path $LogFile -Append | Out-Null

try
{
    Write-Host "============================================================" -ForegroundColor Yellow
    Write-Host " Setting up your FinOps hub (20-40 minutes)."                -ForegroundColor Yellow
    Write-Host " Please do not close this window."                           -ForegroundColor Yellow
    Write-Host "============================================================" -ForegroundColor Yellow

    if (Test-Path $DoneMarker)
    {
        Write-Host "FinOps hub already set up ($DoneMarker exists). Nothing to do."   # not Write-Step: keep the hub details on the desktop
        Set-CloudLabsDeploymentStatus "Successful" "Post deployment completed: FinOps hub is ready"
        Remove-SetupTask
        return
    }

    for ($run = 1; $run -le $MaxRunAttempts; $run++)
    {
        try
        {
            Write-Host ""
            Write-Host "=== Setup run $run of $MaxRunAttempts ===" -ForegroundColor Yellow
            Invoke-FinOpsHubSetup
            Set-CloudLabsDeploymentStatus "Successful" "Post deployment completed: FinOps hub is ready"
            Remove-SetupTask
            break
        }
        catch
        {
            $message = $_.Exception.Message
            Write-Host ""
            Write-Host "Run $run failed: $message" -ForegroundColor Red
            Write-Host $_.ScriptStackTrace

            if ($message.StartsWith($Permanent))
            {
                Set-Status ("FinOps hub setup FAILED and will not retry.`r`n`r`nReason: {0}`r`nLog   : {1}" -f $message.Substring($Permanent.Length), $LogFile)
                Set-CloudLabsDeploymentStatus "Failed" ("FinOps hub setup failed: " + $message.Substring($Permanent.Length))
                Remove-SetupTask
                break
            }

            if ($run -lt $MaxRunAttempts)
            {
                $next = (Get-Date).AddMinutes($RunRetryDelayMinutes)
                Set-Status ("FinOps hub setup hit a problem and will RETRY automatically at {0:HH:mm} (run {1} of {2}).`r`n`r`nLast error: {3}`r`nLog       : {4}" -f $next, ($run + 1), $MaxRunAttempts, $message, $LogFile)
                Write-Host ("Retrying the whole setup at {0:HH:mm}." -f $next) -ForegroundColor Yellow
                Start-Sleep -Seconds ($RunRetryDelayMinutes * 60)
            }
            else
            {
                Set-Status ("FinOps hub setup has not finished yet; it retries automatically every 30 minutes and at the next sign-in.`r`n`r`nLast error: {0}`r`nLog       : {1}" -f $message, $LogFile)
                Write-Host "All $MaxRunAttempts runs failed. The task retries every 30 minutes and at the next sign-in." -ForegroundColor Red
            }
        }
    }
}
finally
{
    Stop-Transcript | Out-Null
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
