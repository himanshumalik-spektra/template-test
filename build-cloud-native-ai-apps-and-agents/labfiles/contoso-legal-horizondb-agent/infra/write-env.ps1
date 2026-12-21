<#
Contoso Legal HorizonDB lab - write the connection settings

Creates, in the lab folder (the parent of this infra folder):
  src/.env                 settings that the Python scripts read
  .vscode/settings.json    a saved "Contoso Legal HorizonDB" connection for the
                           VS Code PostgreSQL extension

Usage (PowerShell 7, from the infra folder, after az login)
  ./write-env.ps1                       # uses Cloud-Native
  ./write-env.ps1 -ResourceGroup <name>

You're prompted for the HorizonDB admin password you chose when you deployed.
src/.env holds a password and a key: never commit it to Git.
#>
param(
  [string] $ResourceGroup = "Cloud-Native",
  [string] $AdminLogin = "labadmin",
  [string] $ChatDeployment = "gpt-5.4",
  [string] $EmbeddingDeployment = "text-embedding-3-small",
  [string] $ApiVersion = "2026-03-05"
)

$ErrorActionPreference = "Stop"
$labRoot = Split-Path -Parent $PSScriptRoot

$securePwd = Read-Host "HorizonDB admin password" -AsSecureString
$adminPwd = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePwd))

$subId = az account show --query id -o tsv
$hdbName = az resource list --resource-group $ResourceGroup --resource-type "Microsoft.HorizonDb/clusters" --query "[0].name" -o tsv
$aiName  = az resource list --resource-group $ResourceGroup --resource-type "Microsoft.CognitiveServices/accounts" --query "[0].name" -o tsv
if (-not $hdbName -or -not $aiName) { throw "HorizonDB cluster or Foundry resource not found in $ResourceGroup." }

# Read-write endpoint of the cluster (the primary node)
$fqdn = az rest --method get `
  --url "https://management.azure.com/subscriptions/$subId/resourceGroups/$ResourceGroup/providers/Microsoft.HorizonDb/clusters/$hdbName/endpoints?api-version=2026-10-01-preview" `
  --query "value[?properties.role=='ReadWrite'].properties.fullyQualifiedDomainName" -o tsv
if (-not $fqdn) { throw "Couldn't read the HorizonDB read-write endpoint." }

$endpoint = az cognitiveservices account show --name $aiName --resource-group $ResourceGroup --query "properties.endpoint" -o tsv
$key = az cognitiveservices account keys list --name $aiName --resource-group $ResourceGroup --query "key1" -o tsv

# Saved connection for the VS Code PostgreSQL extension (no password stored)
$vscodeDir = Join-Path $labRoot ".vscode"
New-Item -ItemType Directory -Path $vscodeDir -Force | Out-Null
$settings = @{
  "pgsql.connections" = @(@{
      authenticationType = "SqlLogin"; database = "postgres"; port = 5432
      profileName = "Contoso Legal HorizonDB"; server = $fqdn; sslmode = "require"; user = $AdminLogin
    })
}
[IO.File]::WriteAllText((Join-Path $vscodeDir "settings.json"), ($settings | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))

# Settings for the Python scripts
$lines = @(
  "# Azure OpenAI deployments in Microsoft Foundry",
  "AZURE_OPENAI_ENDPOINT=$endpoint",
  "AZURE_OPENAI_KEY=$key",
  "AZURE_OPENAI_DEPLOYMENT=$ChatDeployment",
  "AZURE_EMBED_DEPLOYMENT=$EmbeddingDeployment",
  "AZURE_API_VERSION=$ApiVersion",
  "",
  "# Azure HorizonDB connection (read-write endpoint)",
  "AZURE_PG_HOST=$fqdn",
  "AZURE_PG_NAME=postgres",
  "AZURE_PG_USER=$AdminLogin",
  "AZURE_PG_PASSWORD=$adminPwd",
  "AZURE_PG_PORT=5432",
  "AZURE_PG_SSLMODE=require"
)
[IO.File]::WriteAllLines((Join-Path $labRoot "src/.env"), $lines, [Text.UTF8Encoding]::new($false))

Write-Host "Wrote src/.env and .vscode/settings.json in $labRoot"
Write-Host "HorizonDB read-write endpoint: $fqdn"
Write-Host "Foundry endpoint            : $endpoint"
