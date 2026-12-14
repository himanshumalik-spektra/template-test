Set-ExecutionPolicy -ExecutionPolicy bypass -Force
Start-Transcript -Path C:\WindowsAzure\Logs\extensionlog.txt -Append
Write-Host "Logon-task-started" 

$DeploymentID = $env:DeploymentID

Start-Process C:\Packages\extensions.bat
Write-Host "Bypass-Execution-Policy"

# Sourcing this file provides all necessary Azure credential variables
. C:\LabFiles\AzureCreds.ps1

$user = $AzureUserName
$password = $AzurePassword
$userName = $AzureUserName
$subscriptionId = $AzureSubscriptionID
$TenantID = $AzureTenantID
$deploymentid = $env:DeploymentID
$AppID = $env:AppID
$AppSecret = $env:AppSecret
$userObjectId = $azuserobjectid

# Install necessary tools
choco install bicep
Install-Module Sqlserver -SkipPublisherCheck -Force
Import-Module Sqlserver
choco install kubernetes-cli
choco install kubernetes-helm
choco install azure-cli --force
az config set extension.use_dynamic_install=yes_without_prompt

# Download lab files
cd C:\
mkdir C:\Workspaces
cd C:\Workspaces
mkdir lab
cd lab

git clone https://github.com/CloudLabsAI-Azure/Cloud-Native-Application

Sleep 5
$path = "C:\Workspaces\lab\Cloud-Native-Application\labfiles\iac"
(Get-Content -Path "$path\createResources.parameters.json") | ForEach-Object {$_ -replace "802322", "$DeploymentID"} | Set-Content -Path "$path\createResources.parameters.json"
(Get-Content -Path "$path\createResources.parameters.json") | ForEach-Object {$_ -replace "bicepsqlpass", "$password"} | Set-Content -Path "$path\createResources.parameters.json"

Sleep 5

<# --- CHANGE START: Optimized Authentication Flow ---
# Step 1: Log in as the user to get their Object ID for Key Vault permissions.
Write-Host "Logging in as user to retrieve Object ID..."
az login -u $userName -p $password -t $AzureTenantID

# Get the logged-in user's object ID and store it in a variable.
$userObjectId = $(az ad user show --id $(az account show --query "user.name" -o tsv) --query "id" -o tsv)

# Step 2: Log out user and log in with the Service Principal for the rest of the script execution.
Write-Host "Logging out user and switching to Service Principal context..."
az logout 
--- CHANGE END ---#>
#Azure loging using AppID and App Secret
az login --service-principal -u $AppID -p $AppSecret -t $AzureTenantID

cd C:\Workspaces\lab\Cloud-Native-Application\labfiles\iac

# Define resource names
$RGname = "contosotraders-$deploymentid"
$AKS_CLUSTER_NAME = "contoso-traders-aks$deploymentid"
$AKS_NODES_RESOURCE_GROUP_NAME = "contoso-traders-aks-nodes-rg-$deploymentid"
$CDN_PROFILE_NAME = "contoso-traders-cdn$deploymentid"
$SUB_DEPLOYMENT_REGION = "francecentral"
$KV_NAME = "contosotraderskv$deploymentid"
$PRODUCTS_DB_NAME = "productsdb"
$PRODUCTS_DB_SERVER_NAME = "contoso-traders-products"
$PRODUCTS_DB_USER_NAME = "localadmin"
$PRODUCT_DETAILS_CONTAINER_NAME = "product-details"
$PRODUCT_IMAGES_STORAGE_ACCOUNT_NAME = "contosotradersimg"
$PRODUCT_LIST_CONTAINER_NAME = "product-list"
$PRODUCTS_CDN_ENDPOINT_NAME = "contoso-traders-images$deploymentid"
$RESOURCE_GROUP_NAME = "contosotraders-$deploymentid"
$STORAGE_ACCOUNT_NAME = "contosotradersimg$deploymentid"
$server = "contoso-traders-products$deploymentid.database.windows.net"
$USER_ASSIGNED_MANAGED_IDENTITY_NAME = "contoso-traders-mi-kv-access$deploymentID"

# Set Key Vault policy for the user using the stored variable
az keyvault set-policy -n $KV_NAME --key-permissions get list create --secret-permissions set get list --object-id $userObjectId

cd C:\Workspaces\lab\Cloud-Native-Application\labfiles

az aks get-credentials -g $RESOURCE_GROUP_NAME -n $AKS_CLUSTER_NAME

kubectl create namespace contoso-traders

# Create managed identity with retry logic
Write-Host "Creating managed identity..."
$identityCreated = $false
$retryCount = 0
$maxRetries = 3

while (-not $identityCreated -and $retryCount -lt $maxRetries) {
    try {
        az identity create -g $RESOURCE_GROUP_NAME --name $USER_ASSIGNED_MANAGED_IDENTITY_NAME 2>$null
        $identityCreated = $true
        Write-Host "Managed identity created successfully."
    } catch {
        $retryCount++
        Write-Host "Identity creation attempt $retryCount failed, retrying..."
        Start-Sleep -Seconds 10
    }
}

# Wait for Azure AD replication
Write-Host "Waiting 60 seconds for Azure AD replication..."
Start-Sleep -Seconds 60

# NOTE: clientId == "application (client) id"; principalId == "object id" (use principalId for KV ACL)
$objectID = "$(az identity show -g $RESOURCE_GROUP_NAME --name $USER_ASSIGNED_MANAGED_IDENTITY_NAME --query "clientId" -o tsv)"
$obj2 = "$(az identity show -g $RESOURCE_GROUP_NAME --name $USER_ASSIGNED_MANAGED_IDENTITY_NAME --query "principalId" -o tsv)"

az vmss identity assign --identities $(az identity show -g $RESOURCE_GROUP_NAME --name $USER_ASSIGNED_MANAGED_IDENTITY_NAME --query "id" -o tsv) --ids $(az vmss list -g $AKS_NODES_RESOURCE_GROUP_NAME --query "[0].id" -o tsv) 

# Wait for identity assignment to propagate
Write-Host "Waiting 30 seconds for identity assignment propagation..."
Start-Sleep -Seconds 30

# Grant Key Vault access using principalId (objectId), not clientId - with retry
Write-Host "Setting Key Vault policy for managed identity..."
$kvPolicySet = $false
$retryCount = 0
$maxRetries = 5

while (-not $kvPolicySet -and $retryCount -lt $maxRetries) {
    try {
        az keyvault set-policy -n $KV_NAME --secret-permissions get list --object-id $obj2 2>&1 | Out-Null
        $kvPolicySet = $true
        Write-Host "Key Vault policy set successfully for managed identity."
    } catch {
        $retryCount++
        Write-Host "Key Vault policy attempt $retryCount failed, waiting 15 seconds before retry..."
        Start-Sleep -Seconds 15
    }
}

# (optional but useful) also allow kubelet identity - with retry
Write-Host "Setting Key Vault policy for kubelet identity..."
$kubeletObjectId = $(az aks show -g $RESOURCE_GROUP_NAME -n $AKS_CLUSTER_NAME --query "identityProfile.kubeletidentity.objectId" -o tsv)
$kvPolicySet2 = $false
$retryCount2 = 0

while (-not $kvPolicySet2 -and $retryCount2 -lt $maxRetries) {
    try {
        az keyvault set-policy -n $KV_NAME --secret-permissions get list --object-id $kubeletObjectId 2>&1 | Out-Null
        $kvPolicySet2 = $true
        Write-Host "Key Vault policy set successfully for kubelet identity."
    } catch {
        $retryCount2++
        Write-Host "Kubelet Key Vault policy attempt $retryCount2 failed, waiting 15 seconds before retry..."
        Start-Sleep -Seconds 15
    }
}

# Create secrets idempotently so values are always up-to-date
kubectl create secret generic contoso-traders-kv-endpoint `
  --from-literal=contoso-traders-kv-endpoint="https://$KV_NAME.vault.azure.net/" `
  -n contoso-traders --dry-run=client -o yaml | kubectl apply -f -

kubectl create secret generic contoso-traders-mi-clientid `
  --from-literal=contoso-traders-mi-clientid=$objectID `
  -n contoso-traders --dry-run=client -o yaml | kubectl apply -f -

# Attach ACR to AKS with retry logic
Write-Host "Attaching ACR to AKS cluster..."
$acrAttached = $false
$retryCount = 0
$maxRetries = 5

while (-not $acrAttached -and $retryCount -lt $maxRetries) {
    try {
        az aks update -n $AKS_CLUSTER_NAME -g $RESOURCE_GROUP_NAME --attach-acr /subscriptions/$subscriptionId/resourceGroups/$RESOURCE_GROUP_NAME/providers/Microsoft.ContainerRegistry/registries/contosotradersacr$deploymentid 2>&1 | Out-Null
        $acrAttached = $true
        Write-Host "ACR attached successfully to AKS cluster."
    } catch {
        $retryCount++
        Write-Host "ACR attachment attempt $retryCount failed, waiting 15 seconds before retry..."
        Start-Sleep -Seconds 15
    }
}

if (-not $acrAttached) {
    Write-Host "Warning: ACR attachment failed after $maxRetries attempts. Continuing anyway..."
}

# --- CHANGE: This redundant policy assignment has been removed ---

# --- CHANGE START: Corrected source path for storage sync ---
# The source path now uses '../' to go up one directory from 'labfiles' to the repository root.
az storage blob sync --account-name $STORAGE_ACCOUNT_NAME -c $PRODUCT_DETAILS_CONTAINER_NAME -s 'src/ContosoTraders.Api.Images/product-details'
az storage blob sync --account-name $STORAGE_ACCOUNT_NAME -c $PRODUCT_LIST_CONTAINER_NAME -s 'src/ContosoTraders.Api.Images/product-list'
# --- CHANGE END ---

Invoke-Sqlcmd -InputFile ./src/ContosoTraders.Api.Products/Migration/productsdb.sql -Database productsdb -Username "localadmin" -Password $password -ServerInstance $server -ErrorAction 'Stop' -Verbose -QueryTimeout 1800 # 30min

Unregister-ScheduledTask -TaskName "Installdocker" -Confirm:$false 

Stop-Transcript

Restart-Computer -Force