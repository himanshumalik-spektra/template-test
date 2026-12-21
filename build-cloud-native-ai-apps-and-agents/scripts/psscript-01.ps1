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
    $InstallCloudLabsShadow,

    [string]
    $DeploymentID,

    [string]
    $vmAdminUsername,

    [string]
    $vmAdminPassword,

    [string]
    $trainerUserName,

    [string]
    $trainerUserPassword
)

# Runs as a Custom Script Extension (as SYSTEM).
Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append
[Net.ServicePointManager]::SecurityProtocol = "tls12, tls11, tls"

# PowerShell 5.1 progress bars make Invoke-WebRequest / some cmdlets very slow
$ProgressPreference = 'SilentlyContinue'

Start-Process -FilePath "C:\Program Files (x86)\Microsoft\EdgeUpdate\MicrosoftEdgeUpdate.exe" `
    -ArgumentList "/silent /install appguid={56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}&appname=Microsoft%20Edge&needsadmin=True" `
    -Wait

# ---------------------------------------------------------------
# Credentials file
# ---------------------------------------------------------------
Function CreateCredFile($AzureUserName, $AzurePassword, $AzureTenantID, $AzureSubscriptionID, $DeploymentID)
{
    # Create the folder BEFORE downloading into it
    New-Item -ItemType Directory -Path C:\LabFiles -Force | Out-Null

    $WebClient = New-Object System.Net.WebClient
    $WebClient.DownloadFile("https://experienceazure.blob.core.windows.net/templates/cloudlabs-common/AzureCreds.txt","C:\LabFiles\AzureCreds.txt")
    $WebClient.DownloadFile("https://experienceazure.blob.core.windows.net/templates/cloudlabs-common/AzureCreds.ps1","C:\LabFiles\AzureCreds.ps1")

    (Get-Content -Path "C:\LabFiles\AzureCreds.txt") | ForEach-Object {$_ -Replace "AzureUserNameValue", "$AzureUserName"} | Set-Content -Path "C:\LabFiles\AzureCreds.txt"
    (Get-Content -Path "C:\LabFiles\AzureCreds.txt") | ForEach-Object {$_ -Replace "AzurePasswordValue", "$AzurePassword"} | Set-Content -Path "C:\LabFiles\AzureCreds.txt"
    (Get-Content -Path "C:\LabFiles\AzureCreds.txt") | ForEach-Object {$_ -Replace "AzureTenantIDValue", "$AzureTenantID"} | Set-Content -Path "C:\LabFiles\AzureCreds.txt"
    (Get-Content -Path "C:\LabFiles\AzureCreds.txt") | ForEach-Object {$_ -Replace "AzureSubscriptionIDValue", "$AzureSubscriptionID"} | Set-Content -Path "C:\LabFiles\AzureCreds.txt"
    (Get-Content -Path "C:\LabFiles\AzureCreds.txt") | ForEach-Object {$_ -Replace "DeploymentIDValue", "$DeploymentID"} | Set-Content -Path "C:\LabFiles\AzureCreds.txt"

    (Get-Content -Path "C:\LabFiles\AzureCreds.ps1") | ForEach-Object {$_ -Replace "AzureUserNameValue", "$AzureUserName"} | Set-Content -Path "C:\LabFiles\AzureCreds.ps1"
    (Get-Content -Path "C:\LabFiles\AzureCreds.ps1") | ForEach-Object {$_ -Replace "AzurePasswordValue", "$AzurePassword"} | Set-Content -Path "C:\LabFiles\AzureCreds.ps1"
    (Get-Content -Path "C:\LabFiles\AzureCreds.ps1") | ForEach-Object {$_ -Replace "AzureTenantIDValue", "$AzureTenantID"} | Set-Content -Path "C:\LabFiles\AzureCreds.ps1"
    (Get-Content -Path "C:\LabFiles\AzureCreds.ps1") | ForEach-Object {$_ -Replace "AzureSubscriptionIDValue", "$AzureSubscriptionID"} | Set-Content -Path "C:\LabFiles\AzureCreds.ps1"
    (Get-Content -Path "C:\LabFiles\AzureCreds.ps1") | ForEach-Object {$_ -Replace "DeploymentIDValue", "$DeploymentID"} | Set-Content -Path "C:\LabFiles\AzureCreds.ps1"

    Copy-Item "C:\LabFiles\AzureCreds.txt" -Destination "C:\Users\Public\Desktop"
}

CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID

# ---------------------------------------------------------------
# Lab files
# Copy 'Cloudslice\Lab files' from the repo; fall back to searching the
# repo if the layout changes. The clone is only deleted if the copy
# actually put files in the destination.
# ---------------------------------------------------------------
$labRoot     = "C:\LabFiles"
$destination = "C:\LabFiles\lab file"
$repoUrl     = "https://github.com/technofocus-pte/bldaiappagntsdepth.git"
$repoPath    = Join-Path $labRoot "bldaiappagntsdepth"
$expectedSrc = Join-Path $repoPath "Cloudslice\Lab files"

New-Item -ItemType Directory -Path $destination -Force | Out-Null
Set-Location $labRoot

if (Test-Path -LiteralPath $repoPath) {
    Remove-Item -LiteralPath $repoPath -Recurse -Force -ErrorAction SilentlyContinue
}
git clone $repoUrl $repoPath

$source = $null
if (Test-Path -LiteralPath $expectedSrc) {
    $source = $expectedSrc
}
else {
    Write-Output "Expected lab files path not found: $expectedSrc"
    $candidates = @(Get-ChildItem -LiteralPath $repoPath -Directory -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^lab\s*files?$' -and $_.FullName -notmatch '\\\.git(\\|$)' })
    $candidates | ForEach-Object { Write-Output "  Candidate lab files folder: $($_.FullName)" }
    if ($candidates.Count -eq 1) {
        $source = $candidates[0].FullName
        Write-Output "Using: $source"
    }
    else {
        Write-Output "WARNING: Found $($candidates.Count) candidate folders - not guessing. Fix `$expectedSrc."
    }
}

$copied = $false
if ($source) {
    Copy-Item -Path (Join-Path $source '*') -Destination $destination -Recurse -Force
    $copied = (@(Get-ChildItem -LiteralPath $destination -Force -ErrorAction SilentlyContinue)).Count -gt 0
}

if ($copied) {
    Write-Output "Lab files copied to $destination. Removing clone."
    attrib -r "$repoPath\*" /s /d 2>$null
    Remove-Item -LiteralPath $repoPath -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $repoPath) {
        cmd /c rmdir /s /q "$repoPath" | Out-Null
    }
}
else {
    Write-Output "WARNING: Lab files were NOT copied. Leaving clone at $repoPath so the files are still on the VM."
}

# ---------------------------------------------------------------
# Tools
# ---------------------------------------------------------------
choco install gh -y
choco install kubernetes-cli -y
choco install kubernetes-helm -y
choco install terraform -y
choco install python314 -y
choco install jq -y
choco install msys2 -y

Start-Sleep -Seconds 5
choco upgrade nodejs-lts -y

# ---------------------------------------------------------------
# VS Code extensions
# This script runs as SYSTEM and 'code --install-extension' is per-user,
# so extensions go into a shared folder and every user's VS Code is
# pointed at it via the VSCODE_EXTENSIONS machine environment variable.
# ---------------------------------------------------------------
$codeCmd = "C:\Program Files\Microsoft VS Code\bin\code.cmd"
$extDir  = "C:\ProgramData\VSCode\extensions"
$extensions = @(
    "ms-dotnettools.csharp",
    "ms-azuretools.vscode-containers",
    "ms-kubernetes-tools.vscode-kubernetes-tools",
    "ms-kubernetes-tools.vscode-aks-tools",
    "ms-python.python",
    "ms-toolsai.jupyter"
)

if (Test-Path $codeCmd) {
    New-Item -ItemType Directory -Path $extDir -Force | Out-Null
    foreach ($ext in $extensions) {
        & $codeCmd --extensions-dir $extDir --install-extension $ext --force
    }

    # Let lab users read the extensions and install more of their own (BUILTIN\Users)
    icacls $extDir /grant "*S-1-5-32-545:(OI)(CI)M" /T /Q | Out-Null

    # Every user's VS Code loads extensions from the shared folder (takes effect after reboot)
    [Environment]::SetEnvironmentVariable("VSCODE_EXTENSIONS", $extDir, "Machine")

    Write-Output "Extensions installed in $extDir :"
    & $codeCmd --extensions-dir $extDir --list-extensions --show-versions
}
else {
    Write-Output "WARNING: VS Code not found at $codeCmd - extensions not installed."
}

# ---------------------------------------------------------------
# WSL + Docker Desktop
# Official installer: license accepted up front, WSL 2 backend,
# Docker Desktop starts at logon for every user.
# ---------------------------------------------------------------
Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Windows-Subsystem-Linux -All -NoRestart
Enable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -All -NoRestart

New-Item -ItemType Directory -Path C:\Packages -Force | Out-Null

$wslMsi = "C:\Packages\wsl.x64.msi"
(New-Object System.Net.WebClient).DownloadFile(
    "https://github.com/microsoft/WSL/releases/download/3.0.3/wsl.3.0.3.0.x64.msi",
    $wslMsi)
$wslProc = Start-Process -FilePath "msiexec.exe" `
    -ArgumentList "/i `"$wslMsi`" /qn /norestart /l*v C:\WindowsAzure\Logs\wsl-install.log" `
    -Wait -PassThru
Write-Output "WSL MSI exit code: $($wslProc.ExitCode)  (0 or 3010 = success)"

$dockerInstaller = "C:\Packages\DockerDesktopInstaller.exe"
(New-Object System.Net.WebClient).DownloadFile(
    "https://desktop.docker.com/win/main/amd64/Docker%20Desktop%20Installer.exe",
    $dockerInstaller)

$dockerProc = Start-Process -FilePath $dockerInstaller `
    -ArgumentList "install", "--quiet", "--accept-license", "--backend=wsl-2", "--always-run-service" `
    -Wait -PassThru
Write-Output "Docker Desktop installer exit code: $($dockerProc.ExitCode)"

# Let the lab users run Docker without elevation
net localgroup docker-users $vmAdminUsername /add
if ($trainerUserName) { net localgroup docker-users $trainerUserName /add }

# Start Docker Desktop for any user who signs in
$dockerExe = "C:\Program Files\Docker\Docker\Docker Desktop.exe"
if (Test-Path $dockerExe) {
    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut("C:\ProgramData\Microsoft\Windows\Start Menu\Programs\StartUp\Docker Desktop.lnk")
    $lnk.TargetPath = $dockerExe
    $lnk.Save()
}
else {
    Write-Output "WARNING: Docker Desktop not found at $dockerExe after install."
}

# ---------------------------------------------------------------
# Lab 02 (Caldova / LAB722) - tools and lab source
# Tested by hand on the lab VM on 21 Dec 2026. Everything is installed
# machine-wide because this script runs as SYSTEM:
#   PowerShell 7      (lab scripts need 7.3+)
#   Python 3.13       (side by side with choco python314: 3.14 can't build DuckDB)
#   Azure CLI latest  (lab needs 2.86+; the image has 2.82)
#   azd               (lab needs 1.35.1+)
#   aca Sandbox CLI   (its installer is per-user, so install to Program Files)
#   Lab source + .venv in C:\LabFiles\agenticappsonazurecontainerapps
# Each step is wrapped so a failure is logged and doesn't stop Lab 01 setup.
# ---------------------------------------------------------------
Function Invoke-Lab02Step([string]$Name, [scriptblock]$Action)
{
    Write-Output "==> Lab 02: $Name"
    try { & $Action }
    catch { Write-Output "WARNING: Lab 02 step '$Name' failed: $($_.Exception.Message)" }
}

Function Add-MachinePath([string]$Dir)
{
    $mp = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    if (($mp -split ';') -notcontains $Dir) {
        [Environment]::SetEnvironmentVariable('Path', "$mp;$Dir", 'Machine')
    }
    if (($env:Path -split ';') -notcontains $Dir) { $env:Path = "$env:Path;$Dir" }
}

$lab02Packages = "C:\Packages\lab02"
New-Item -ItemType Directory -Path $lab02Packages -Force | Out-Null

Invoke-Lab02Step 'PowerShell 7' {
    if (-not (Test-Path "$env:ProgramFiles\PowerShell\7\pwsh.exe")) {
        Invoke-Expression "& { $(Invoke-RestMethod https://aka.ms/install-powershell.ps1) } -UseMSI -Quiet"
    }
    Write-Output "pwsh present: $(Test-Path "$env:ProgramFiles\PowerShell\7\pwsh.exe")"
}

Invoke-Lab02Step 'Python 3.13' {
    $pyVer = '3.13.17'
    $pyExe = Join-Path $lab02Packages "python-$pyVer-amd64.exe"
    (New-Object System.Net.WebClient).DownloadFile("https://www.python.org/ftp/python/$pyVer/python-$pyVer-amd64.exe", $pyExe)
    $p = Start-Process $pyExe -ArgumentList '/quiet InstallAllUsers=1 PrependPath=0 Include_launcher=1 Include_test=0' -Wait -PassThru
    Write-Output "Python $pyVer installer exit code: $($p.ExitCode)"
}

Invoke-Lab02Step 'Azure CLI (latest)' {
    $azMsi = Join-Path $lab02Packages 'azure-cli.msi'
    (New-Object System.Net.WebClient).DownloadFile('https://aka.ms/installazurecliwindowsx64', $azMsi)
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$azMsi`" /qn /norestart /l*v C:\WindowsAzure\Logs\azure-cli-install.log" -Wait -PassThru
    Write-Output "Azure CLI MSI exit code: $($p.ExitCode)"
}

Invoke-Lab02Step 'Azure Developer CLI' {
    # Administrative extract of the signed MSI into Program Files: machine-wide,
    # independent of the per-user default of the MSI / install-azd.ps1.
    $azdMsi = Join-Path $lab02Packages 'azd-windows-amd64.msi'
    (New-Object System.Net.WebClient).DownloadFile('https://azuresdkartifacts.z5.web.core.windows.net/azd/standalone/release/stable/azd-windows-amd64.msi', $azdMsi)
    if ((Get-AuthenticodeSignature $azdMsi).Status -ne 'Valid') { throw 'azd MSI signature is not valid' }
    $extract = Join-Path $lab02Packages 'azd-extract'
    Start-Process msiexec.exe -ArgumentList "/a `"$azdMsi`" /qn TARGETDIR=`"$extract`"" -Wait
    $azdExe = Get-ChildItem $extract -Recurse -Filter azd.exe | Select-Object -First 1
    if (-not $azdExe) { throw 'azd.exe not found in the MSI' }
    $azdDir = "$env:ProgramFiles\Azure Dev CLI"
    New-Item -ItemType Directory -Path $azdDir -Force | Out-Null
    Copy-Item (Join-Path $azdExe.DirectoryName '*') $azdDir -Recurse -Force
    Add-MachinePath $azdDir
    & "$azdDir\azd.exe" version
}

Invoke-Lab02Step 'aca Sandbox CLI' {
    $acaDir = "$env:ProgramFiles\aca\bin"
    $acaInstaller = [scriptblock]::Create((Invoke-RestMethod https://aka.ms/aca-cli-install-ps))
    & $acaInstaller -InstallDir $acaDir
    Add-MachinePath $acaDir
    & "$acaDir\aca.exe" --version
}

Invoke-Lab02Step 'Lab source and Python environment' {
    $lab02Repo = 'C:\LabFiles\agenticappsonazurecontainerapps'
    if (-not (Test-Path $lab02Repo)) {
        git clone https://github.com/technofocus-pte/agenticappsonazurecontainerapps.git $lab02Repo
    }
    Push-Location $lab02Repo
    & "$env:SystemRoot\py.exe" -3.13 -m venv .venv
    & .\.venv\Scripts\python.exe -m pip install --upgrade pip --quiet
    & .\.venv\Scripts\python.exe -m pip install -r .\infra\local-reactor\requirements.txt --quiet
    Write-Output "venv: $(& .\.venv\Scripts\python.exe --version)"
    Get-ChildItem -Recurse -Include *.ps1 | Unblock-File
    Pop-Location
    # azd writes .azure and .build-contexts inside the repo: let lab users modify it (BUILTIN\Users)
    icacls $lab02Repo /grant "*S-1-5-32-545:(OI)(CI)M" /T /Q | Out-Null
}

# ---------------------------------------------------------------
# Stop Windows Update from installing/rebooting during the lab
# (lab VMs are short-lived; remove this block if policy requires updates)
# ---------------------------------------------------------------
$wuPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU"
New-Item -Path $wuPath -Force | Out-Null
Set-ItemProperty -Path $wuPath -Name "NoAutoUpdate" -Value 1 -Type DWord

# ---------------------------------------------------------------
# Shadow / trainer account
# ---------------------------------------------------------------
Function updateVMShadowFile
{
    $drivepath = "C:\Users\Public\Documents"
    (Get-Content -Path "$drivepath\Shadow.ps1") | ForEach-Object {$_ -Replace "vmAdminUsernameValue", "$vmAdminUsername"} | Set-Content -Path "$drivepath\Shadow.ps1"
    net user $trainerUserName $trainerUserPassword
}
updateVMShadowFile

# ---------------------------------------------------------------
# CloudLabs VM Agent (validator) - binaries must be on the image
# ---------------------------------------------------------------
Function RunModernVmValidator
{
    $agentExe = "C:\CloudLabs\Validator\VMAgent\Spektra.CloudLabs.VMAgent.exe"
    if (Test-Path $agentExe) {
        sc.exe create "Spektra CloudLabs VM Agent" binPath= "$agentExe" start= auto
        sc.exe start "Spektra CloudLabs VM Agent"
    }
    else {
        Write-Output "WARNING: VM Agent not found at $agentExe - validator service not created."
    }
}
RunModernVmValidator

# ---------------------------------------------------------------
# Reboot (CSE-safe)
# Rebooting inside a CSE before it reports success can leave the
# extension stuck or re-run the script after boot. So: schedule the
# reboot 2 minutes out, exit 0 so CSE reports success, then the VM
# restarts to activate WSL / VirtualMachinePlatform for Docker.
# ---------------------------------------------------------------
Write-Output "Scheduling reboot in 120 seconds to finish enabling WSL / VirtualMachinePlatform."
shutdown.exe /r /t 120 /c "CloudLabs setup complete - restarting to enable WSL for Docker" /d p:4:1

Stop-Transcript
exit 0