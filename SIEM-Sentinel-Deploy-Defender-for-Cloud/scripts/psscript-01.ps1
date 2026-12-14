<#
    psscript-01.ps1 - stage 1 of 2 for the lab
    "SIEM with Microsoft Sentinel - Deploy Microsoft Defender for Cloud".

    Runs as SYSTEM at first boot (userData on the Spektra cloudlabs-windows-jumpvm image, cwd
    C:\CloudLabs). Machine-level work only:
      1. CloudLabs mandatory sequence (prep, status agent, cred file, trainer shadow, validator).
      2. Installs the Hyper-V role and management tools (the guide opens Hyper-V Manager).
      3. Downloads the Windows Server 2022 evaluation VHD and writes an unattend file into it, so
         VM1 boots with the computer name VM1 and the Administrator password shown in the
         Environment tab as VM1 Password (the lab VM admin password).
      4. Desktop shortcuts for Hyper-V Manager and the Azure portal (Public Desktop).
      5. Stages logontask-01.ps1, one-shot autologon, status Pending, reboot.
    VM1 itself is created by logontask-01.ps1 after the reboot, because the Hyper-V role is only
    active once the machine has restarted.

    Argument names MUST match the userData argument variables in deploy-01.json (arg1LabVM to
    arg5LabVM) exactly.
#>
Param (
    [Parameter(Mandatory = $true)]
    [string]$AzureUserName,
    [string]$AzurePassword,
    [string]$AzureTenantID,
    [string]$AzureSubscriptionID,
    [string]$ODLID,
    [string]$DeploymentID,
    [string]$vmAdminUsername,
    [string]$vmAdminPassword,
    [string]$trainerUserName,
    [string]$trainerUserPassword
)

$ErrorActionPreference = 'Stop'

New-Item -ItemType Directory -Path 'C:\WindowsAzure\Logs' -Force | Out-Null
Start-Transcript -Path 'C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt' -Append

$PSBoundParameters.GetEnumerator() | Where-Object { $_.Key -notmatch 'Password' } |
    Sort-Object Key | Format-Table -AutoSize

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue'

# ==== Lab constants
# Folder of this template (GitHub raw, test branch). Switch to the CloudLabs template blob before publishing.
$templateBaseUrl = 'https://raw.githubusercontent.com/himanshumalik-spektra/template-test/refs/heads/defender-for-cloud-lab-template/SIEM-Sentinel-Deploy-Defender-for-Cloud'
# Windows Server 2022 Datacenter evaluation VHD (English), "VHD download" on
# https://www.microsoft.com/evalcenter/download-windows-server-2022
# Re-check this link before each delivery; for large events copy the VHD to the template blob and
# point this variable there instead.
$vm1VhdUrl  = 'https://go.microsoft.com/fwlink/p/?linkid=2195166&clcid=0x409&culture=en-us&country=us'
$vm1Folder  = 'C:\VMs\VM1'
$vm1VhdPath = Join-Path $vm1Folder 'VM1.vhd'

try {
    # ==== Dot-source the shared CloudLabs library (baked copy first, then CSE layouts, then blob)
    $path = (Get-Location).Path
    $commonCandidates = @(
        'C:\CloudLabs\cloudlabs-common\cloudlabs-windows-functions.ps1',
        (Join-Path $path 'cloudlabs-common\cloudlabs-windows-functions.ps1'),
        (Join-Path $path 'cloudlabs-windows-functions.ps1')
    )
    $common = $commonCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $common) {
        New-Item -ItemType Directory -Path 'C:\LabFiles' -Force | Out-Null
        $common = 'C:\LabFiles\cloudlabs-windows-functions.ps1'
        Invoke-WebRequest -Uri 'https://experienceazure.blob.core.windows.net/templates/cloudlabs-common/cloudlabs-windows-functions.ps1' `
                          -OutFile $common -UseBasicParsing
    }
    if (-not (Test-Path $common)) { throw "cloudlabs-windows-functions.ps1 not found (probed: $($commonCandidates -join '; ') + blob fallback)" }
    . $common
    $ErrorActionPreference = 'Stop'

    # ==== Mandatory CloudLabs sequence (library functions expect ErrorActionPreference Continue)
    $ErrorActionPreference = 'Continue'
    # On a re-run (runuserdata started again), Set-ExecutionPolicy inside these functions throws a
    # terminating "Security error" because the policy is already overridden at a more specific
    # scope. Log each failure as a warning so one library call cannot abort the lab setup.
    function Invoke-CloudLabsStep([string]$Name, [scriptblock]$Step) {
        try { & $Step } catch { Write-Warning "$Name : $($_.Exception.Message)" }
    }
    Invoke-CloudLabsStep 'WindowsServerCommon' { WindowsServerCommon }
    Invoke-CloudLabsStep 'CloudLabsManualAgent Install' { CloudLabsManualAgent Install }
    Invoke-CloudLabsStep 'CreateCredFile' { CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID }
    # The win2019 jump-VM image already contains the 'instructor' account: reset it to the
    # Trainer Password so the instructor shadow uses the value shown in the Trainer Password output.
    $existingTrainer = Get-LocalUser -Name $trainerUserName -ErrorAction SilentlyContinue
    if ($existingTrainer) {
        $existingTrainer | Set-LocalUser -Password (ConvertTo-SecureString $trainerUserPassword -AsPlainText -Force)
        $existingTrainer | Enable-LocalUser
        Add-LocalGroupMember -Group 'Administrators' -Member $trainerUserName -ErrorAction SilentlyContinue
    }
    Invoke-CloudLabsStep 'Enable-CloudLabsEmbeddedShadow' { Enable-CloudLabsEmbeddedShadow $vmAdminUsername $trainerUserName $trainerUserPassword }
    Invoke-CloudLabsStep 'InstallModernVmValidator' { InstallModernVmValidator }
    $ErrorActionPreference = 'Stop'

    New-Item -ItemType Directory -Path 'C:\LabFiles' -Force | Out-Null
    if ($common -ne 'C:\LabFiles\cloudlabs-windows-functions.ps1') {
        Copy-Item $common 'C:\LabFiles\cloudlabs-windows-functions.ps1' -Force
    }

    # ==== Machine-scope state the logontask reads (it takes no parameters)
    [Environment]::SetEnvironmentVariable('DeploymentID', $DeploymentID, 'Machine')
    [Environment]::SetEnvironmentVariable('AzureSubscriptionID', $AzureSubscriptionID, 'Machine')

    # ==== Hyper-V role (active after the reboot at the end of this script)
    Write-Host '==== Installing Hyper-V'
    $hv = Install-WindowsFeature -Name Hyper-V -IncludeManagementTools
    if (-not $hv.Success) { throw 'Hyper-V role install failed. Check that the VM size supports nested virtualization and Trusted Launch is off.' }
    $tools = Install-WindowsFeature -Name RSAT-Hyper-V-Tools -IncludeAllSubFeature
    if (-not $tools.Success) { throw 'Hyper-V management tools install failed' }

    # ==== VM1 disk: download the evaluation VHD (bounded retries, size check)
    Write-Host '==== Downloading the VM1 evaluation VHD'
    New-Item -ItemType Directory -Path $vm1Folder -Force | Out-Null
    $downloaded = $false
    for ($attempt = 1; $attempt -le 3 -and -not $downloaded; $attempt++) {
        if (Test-Path $vm1VhdPath) { Remove-Item $vm1VhdPath -Force }
        & "$env:SystemRoot\System32\curl.exe" -L -s -S --fail --retry 5 --retry-delay 15 -o $vm1VhdPath $vm1VhdUrl
        if ($LASTEXITCODE -eq 0 -and (Test-Path $vm1VhdPath) -and ((Get-Item $vm1VhdPath).Length -gt 5GB)) {
            $downloaded = $true
        }
        else {
            Write-Warning "VHD download attempt $attempt failed (curl exit code $LASTEXITCODE)"
            Start-Sleep -Seconds (30 * $attempt)
        }
    }
    if (-not $downloaded) { throw 'VM1 evaluation VHD download failed after 3 attempts' }
    Write-Host ('VHD size: {0:N1} GB' -f ((Get-Item $vm1VhdPath).Length / 1GB))

    # ==== VM1 disk: offline unattend (computer name VM1, Administrator password, no OOBE pages)
    Write-Host '==== Writing unattend.xml into the VM1 disk'
    $xmlPassword = [Security.SecurityElement]::Escape($vmAdminPassword)
    $unattend = @"
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="specialize">
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <ComputerName>VM1</ComputerName>
      <TimeZone>UTC</TimeZone>
    </component>
  </settings>
  <settings pass="oobeSystem">
    <component name="Microsoft-Windows-International-Core" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <InputLocale>en-US</InputLocale>
      <SystemLocale>en-US</SystemLocale>
      <UILanguage>en-US</UILanguage>
      <UserLocale>en-US</UserLocale>
    </component>
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <OOBE>
        <HideEULAPage>true</HideEULAPage>
        <HideLocalAccountScreen>true</HideLocalAccountScreen>
        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>
        <HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE>
        <NetworkLocation>Work</NetworkLocation>
        <ProtectYourPC>3</ProtectYourPC>
      </OOBE>
      <UserAccounts>
        <AdministratorPassword>
          <Value>$xmlPassword</Value>
          <PlainText>true</PlainText>
        </AdministratorPassword>
      </UserAccounts>
    </component>
  </settings>
</unattend>
"@
    $mount = Mount-DiskImage -ImagePath $vm1VhdPath -PassThru
    try {
        $disk = $mount | Get-Disk
        $windowsVolume = $null
        for ($i = 0; $i -lt 12 -and -not $windowsVolume; $i++) {
            $windowsVolume = Get-Partition -DiskNumber $disk.Number |
                Where-Object { $_.DriveLetter -and (Test-Path ("{0}:\Windows\System32" -f $_.DriveLetter)) } |
                Select-Object -First 1
            if (-not $windowsVolume) { Start-Sleep -Seconds 5 }
        }
        if (-not $windowsVolume) { throw 'Windows partition not found in the VM1 VHD' }
        $panther = '{0}:\Windows\Panther' -f $windowsVolume.DriveLetter
        New-Item -ItemType Directory -Path $panther -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $panther 'unattend.xml'), $unattend, (New-Object Text.UTF8Encoding($false)))
    }
    finally {
        Dismount-DiskImage -ImagePath $vm1VhdPath | Out-Null
    }

    # ==== VM1 credential handed to the logontask (Administrators and SYSTEM only; the logontask
    #      deletes it when it finishes). Same value as the VM1 Password output.
    $secretPath = Join-Path $vm1Folder 'vm1.secret'
    [IO.File]::WriteAllText($secretPath, $vmAdminPassword, (New-Object Text.UTF8Encoding($false)))
    & icacls.exe $secretPath /inheritance:r /grant:r 'SYSTEM:F' 'BUILTIN\Administrators:F' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not restrict access to the VM1 credential file' }

    # ==== Public Desktop shortcuts named as the guide refers to them
    $shell = New-Object -ComObject WScript.Shell
    $publicDesktop = 'C:\Users\Public\Desktop'
    $hvLink = $shell.CreateShortcut((Join-Path $publicDesktop 'Hyper-V Manager.lnk'))
    $hvLink.TargetPath = "$env:SystemRoot\System32\virtmgmt.msc"
    $hvLink.Save()
    $edge = Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'
    if ((Test-Path $edge) -and -not (Get-ChildItem $publicDesktop -Filter 'Azure Portal*.lnk' -ErrorAction SilentlyContinue)) {
        $portalLink = $shell.CreateShortcut((Join-Path $publicDesktop 'Azure Portal.lnk'))
        $portalLink.TargetPath = $edge
        $portalLink.Arguments = 'https://portal.azure.com'
        $portalLink.IconLocation = "$edge,0"
        $portalLink.Save()
    }

    # ==== Stage the logontask + one-shot autologon as the lab VM admin
    Invoke-WebRequest -Uri "$templateBaseUrl/scripts/logontask-01.ps1" -OutFile 'C:\LabFiles\logontask-01.ps1' -UseBasicParsing

    $winlogon = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
    Set-ItemProperty $winlogon -Name AutoAdminLogon  -Value '1' -Type String
    Set-ItemProperty $winlogon -Name DefaultUsername -Value "$env:ComputerName\$vmAdminUsername" -Type String
    Set-ItemProperty $winlogon -Name DefaultPassword -Value $vmAdminPassword -Type String
    Set-ItemProperty $winlogon -Name AutoLogonCount  -Value 1 -Type DWord

    $trigger = New-ScheduledTaskTrigger -AtLogOn
    $action  = New-ScheduledTaskAction -Execute 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' `
               -Argument '-ExecutionPolicy Unrestricted -WindowStyle Hidden -File C:\LabFiles\logontask-01.ps1'
    Register-ScheduledTask -TaskName 'Setup' -Trigger $trigger -Action $action `
        -User "$env:ComputerName\$vmAdminUsername" -RunLevel Highest -Force | Out-Null

    # ==== Status: Pending (setStatus reads these from script scope)
    if (-not (Get-ChocoInstallReport)) { throw 'One or more package installs failed - see C:\WindowsAzure\Logs\cloudlabscommoninstaller.txt' }
    $Validstatus  = 'Pending'
    $Validmessage = 'Post Deployment is Pending'
    CloudLabsManualAgent setStatus
}
catch {
    $Validstatus  = 'Failed'
    $Validmessage = (($_.Exception.Message -replace '[^\x20-\x7E]', ' ') -replace '["$\\]', ' ')
    try { CloudLabsManualAgent setStatus } catch {}
    Write-Warning $_.Exception.Message
    if (Get-ScheduledTask -TaskName 'runuserdata' -ErrorAction SilentlyContinue) {
        Disable-ScheduledTask -TaskName 'runuserdata' | Out-Null
    }
    Stop-Transcript
    # No reboot on failure: leave the machine inspectable.
    exit 1
}

Stop-Transcript

# The baked run-userdata wrapper disables 'runuserdata' only after this script returns; the reboot
# below would kill it first, so disable the task here or the whole setup re-runs at next boot.
if (Get-ScheduledTask -TaskName 'runuserdata' -ErrorAction SilentlyContinue) {
    Disable-ScheduledTask -TaskName 'runuserdata' | Out-Null
}

# Reboot: activates Hyper-V, then one-shot autologon fires the 'Setup' task (logontask-01.ps1).
Restart-Computer -Force
