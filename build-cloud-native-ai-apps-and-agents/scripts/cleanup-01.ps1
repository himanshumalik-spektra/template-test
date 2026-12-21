<#
  Build cloud-native AI apps and agents - clean-up for Lab 02 (Caldova / LAB722).

  Deleting the lab resource groups removes every Azure resource, but Lab 02's
  azd deployment also registers an app in Microsoft Entra ID:
      "LAB722 lab02-rg-<DeploymentID> reactor execution API"
  It lives outside the resource groups, so this script removes it and,
  optionally, the Lab 02 resource group.

  Run it with an identity that can delete app registrations in the lab tenant
  (Application.ReadWrite.All or Application Administrator) and, with
  -DeleteResourceGroup, Contributor on the lab subscription.
  Either sign in with Azure CLI first, or pass a service principal.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)] [string] $DeploymentID,
    [string] $AzureTenantID,
    [string] $AzureSubscriptionID,
    [string] $ClientId,
    [string] $ClientSecret,
    [switch] $DeleteResourceGroup
)

$ErrorActionPreference = 'Continue'
$rgName  = "lab02-rg-$DeploymentID"
$appName = "LAB722 $rgName reactor execution API"

if ($ClientId -and $ClientSecret -and $AzureTenantID) {
    az login --service-principal -u $ClientId -p $ClientSecret --tenant $AzureTenantID --allow-no-subscriptions -o none
}
if ($AzureSubscriptionID) { az account set --subscription $AzureSubscriptionID }

# App registration(s) created by the Lab 02 deployment
$apps = az ad app list --display-name $appName --query "[].{id:id, appId:appId}" -o json | ConvertFrom-Json
if (-not $apps) {
    Write-Output "No app registration named '$appName' found."
}
foreach ($app in $apps) {
    Write-Output "Deleting app registration '$appName' (appId $($app.appId))"
    az ad app delete --id $app.id
}

if ($DeleteResourceGroup) {
    if ((az group exists --name $rgName) -eq 'true') {
        Write-Output "Deleting resource group $rgName"
        az group delete --name $rgName --yes --no-wait
    }
    else {
        Write-Output "Resource group $rgName not found."
    }
}
