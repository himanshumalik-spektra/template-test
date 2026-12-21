<#
Contoso Legal HorizonDB lab - deploy the lab resources into an EXISTING resource group

Built for a cloud slice: the script never creates or deletes a resource group.
It only needs Contributor rights on the resource group you pass.

What this script does
  1. Checks that the resource group exists and finds your public IP address
  2. Checks the resource providers (registers them only if you're allowed to)
  3. Deploys deploy-horizondb-lab.bicep into the resource group:
       - Azure HorizonDB cluster (PostgreSQL 17), pool with 2 nodes x 2 vCores, HA
       - Parameter group that allows the lab extensions
         (azure_ai, vector, age, pg_diskann, pg_durable, pg_textsearch)
       - Firewall rule for YOUR public IP only
       - Microsoft Foundry resource + project
       - Model deployments: gpt-5.4 and text-embedding-3-small
  4. Assigns the parameter group to the pool and waits until it's in sync

Usage (PowerShell 7, from the infra folder)
  ./deploy-lab.ps1                                   # Cloud-Native, in its own region
  ./deploy-lab.ps1 -ResourceGroup Cloud-Native -Location eastus2

-Location is optional. Leave it out to use the resource group's region. Pass it only
if your instructor tells you to use another region for HorizonDB and the models.

You're prompted for the HorizonDB admin password. Use 12+ characters with upper case,
lower case, a number and a symbol. Keep it: you need it in the next tasks.
#>
param(
  [string] $ResourceGroup = "Cloud-Native",
  [string] $Location = "",
  [string] $AdminLogin = "labadmin",
  [int] $EmbeddingCapacity = 1000,
  [int] $ChatCapacity = 250,
  [string] $ClientIp = ""
)

$ErrorActionPreference = "Stop"

Write-Host "`n[1/5] Checking the resource group $ResourceGroup..."
$rgLocation = az group show --name $ResourceGroup --query location -o tsv 2>$null
if (-not $rgLocation) {
  throw "Resource group '$ResourceGroup' wasn't found. Check the name on the lab's Resources tab and run 'az account show' to check the subscription."
}
if (-not $Location) { $Location = $rgLocation }
Write-Host "      Resource group region: $rgLocation   Deployment region: $Location"

$securePwd = Read-Host "HorizonDB admin password" -AsSecureString
$adminPwd = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePwd))

$myIp = if ($ClientIp) { $ClientIp } else { (Invoke-RestMethod -Uri "https://api.ipify.org").Trim() }
Write-Host "      Your public IP: $myIp (only this address can reach HorizonDB)"

Write-Host "[2/5] Checking the resource providers..."
foreach ($ns in @("Microsoft.HorizonDb", "Microsoft.CognitiveServices")) {
  $state = az provider show --namespace $ns --query registrationState -o tsv 2>$null
  if ($state -eq "Registered") {
    Write-Host "      $ns is registered."
  } else {
    Write-Host "      $ns is '$state'. Trying to register it..."
    az provider register --namespace $ns --wait --only-show-errors 2>$null
    if ($LASTEXITCODE -ne 0) {
      Write-Warning "Couldn't register $ns (the cloud slice may not allow it). Ask your instructor if the deployment fails."
    }
  }
}

Write-Host "[3/5] Deploying HorizonDB and Foundry into $ResourceGroup (15-25 minutes)..."
$deploymentName = "contoso-legal-lab-$(Get-Date -Format 'yyyyMMddHHmm')"
az deployment group create --resource-group $ResourceGroup --name $deploymentName `
  --template-file "$PSScriptRoot/deploy-horizondb-lab.bicep" `
  --parameters location=$Location administratorLogin=$AdminLogin administratorLoginPassword=$adminPwd `
               clientIpAddress=$myIp embeddingCapacity=$EmbeddingCapacity chatCapacity=$ChatCapacity `
  --output none
if ($LASTEXITCODE -ne 0) { throw "Deployment failed. In the Azure portal, open $ResourceGroup > Settings > Deployments to see the error." }

$outputs = az deployment group show --resource-group $ResourceGroup --name $deploymentName --query properties.outputs -o json | ConvertFrom-Json
$hdbName = $outputs.horizonDbClusterName.value
$paramGroupId = $outputs.parameterGroupId.value
$subId = az account show --query id -o tsv
$poolId = "/subscriptions/$subId/resourceGroups/$ResourceGroup/providers/Microsoft.HorizonDb/clusters/$hdbName/pools/defaultpool"

Write-Host "[4/5] Applying the parameter group to the pool..."
az config set extension.dynamic_install_allow_preview=true --only-show-errors
az extension add --name horizondb --allow-preview true --upgrade --only-show-errors
az horizondb cluster pool update --resource-group $ResourceGroup --cluster-name $hdbName --pool-name defaultpool `
  --parameter-group-resource-id $paramGroupId --only-show-errors --output none
if ($LASTEXITCODE -ne 0) { throw "Pool update failed." }

Write-Host "[5/5] Waiting for the parameter group to be in sync..."
$deadline = (Get-Date).AddMinutes(15)
do {
  Start-Sleep -Seconds 15
  $sync = az rest --method get --url "https://management.azure.com${poolId}?api-version=2026-10-01-preview" `
    --query properties.parameterGroup.syncStatus -o tsv
  Write-Host "      Parameter group status: $sync"
} until ($sync -eq "InSync" -or (Get-Date) -gt $deadline)
if ($sync -ne "InSync") { throw "The parameter group isn't in sync yet. Check Settings > Parameters on the HorizonDB cluster." }

Write-Host "`nDone."
Write-Host "  Resource group    : $ResourceGroup"
Write-Host "  HorizonDB cluster : $hdbName"
Write-Host "  Foundry resource  : $($outputs.foundryResourceName.value)"
Write-Host "  Foundry project   : $($outputs.foundryProjectName.value)"
Write-Host "`nNext: ./write-env.ps1 -ResourceGroup $ResourceGroup"
