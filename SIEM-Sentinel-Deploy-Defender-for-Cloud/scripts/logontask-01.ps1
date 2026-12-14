<#
    logontask-01.ps1 - stage 2 of 2 for the lab
    "SIEM with Microsoft Sentinel - Deploy Microsoft Defender for Cloud".

    Launched by the scheduled task 'Setup' (RunLevel Highest) at the one-shot autologon after
    psscript-01.ps1 reboots the VM. Runs as the lab VM admin under Windows PowerShell 5.1 and takes
    no parameters.

    1. Creates the internal Hyper-V switch 'VM1-NAT' with a NAT (192.168.100.0/24, host .1).
    2. Creates VM1 (Generation 1, 2 vCPU, 4 GB) from C:\VMs\VM1\VM1.vhd, staged by psscript, and
       starts it. The disk carries an unattend file: computer name VM1, Administrator password =
       VM1 Password output.
    3. Configures VM1 over PowerShell Direct (no network needed): static IP 192.168.100.10, DNS,
       a firewall rule that blocks the Azure IMDS endpoints (required to onboard a machine that
       runs on Azure to Azure Arc), an Azure Portal desktop shortcut, Edge first-run and Server
       Manager pop-ups off.
    4. Validation table drives the FINAL status (Succeeded or Failed with the failing checks).
    5. Cleanup: deletes the VM1 credential file, clears the autologon password, unregisters
       'Setup'. VM1 is left running.
#>

$ErrorActionPreference = 'Stop'

$start = Get-Date
New-Item -ItemType Directory -Path 'C:\WindowsAzure\Logs' -Force | Out-Null
Start-Transcript -Path 'C:\WindowsAzure\Logs\CloudLabsLogOnTask.txt' -Append

Function SetDeploymentStatus($s, $m) {
    (Get-Content 'C:\WindowsAzure\Logs\status-sample.txt') -replace 'ReplaceStatus', $s `
        -replace 'ReplaceMessage', $m | Set-Content 'C:\WindowsAzure\Logs\validationstatus.txt'
}

function ConvertTo-StatusText {
    param([string]$Text)
    $clean = (($Text -replace '[^\x20-\x7E]', ' ') -replace '["$\\]', ' ').Trim()
    if ($clean.Length -gt 450) { $clean = $clean.Substring(0, 447) + '...' }
    return $clean
}

# ==== Lab constants
$vmName        = 'VM1'
$switchName    = 'VM1-NAT'
$natName       = 'VM1-NAT'
$natPrefix     = '192.168.100.0/24'
$hostIp        = '192.168.100.1'
$vm1Ip         = '192.168.100.10'
$vm1Dns        = @('168.63.129.16', '8.8.8.8')
$vm1Folder     = 'C:\VMs\VM1'
$vm1VhdPath    = Join-Path $vm1Folder 'VM1.vhd'
$secretPath    = Join-Path $vm1Folder 'vm1.secret'
$publicDesktop = 'C:\Users\Public\Desktop'

try {
    . 'C:\LabFiles\cloudlabs-windows-functions.ps1'
    $ErrorActionPreference = 'Stop'

    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User')

    Import-Module Hyper-V

    # At the first logon after the reboot, the Hyper-V Virtual Machine Management service (vmms)
    # can still be starting; New-VMSwitch then fails with "object not found" (test deployment
    # 2527210). Wait for it, bounded to 5 minutes.
    $vmmsReady = $false
    for ($i = 0; $i -lt 30 -and -not $vmmsReady; $i++) {
        try {
            Start-Service -Name vmms -ErrorAction SilentlyContinue
            $null = Get-VMHost -ErrorAction Stop
            $null = Get-VMSwitch -ErrorAction Stop
            $vmmsReady = $true
        }
        catch { Start-Sleep -Seconds 10 }
    }
    if (-not $vmmsReady) { throw 'Hyper-V Virtual Machine Management service was not ready after 5 minutes' }
    Start-Sleep -Seconds 15

    if (-not (Test-Path $secretPath)) { throw "VM1 credential file missing ($secretPath)" }
    $vm1Password = [IO.File]::ReadAllText($secretPath)
    $vm1Cred = New-Object System.Management.Automation.PSCredential('Administrator', (ConvertTo-SecureString $vm1Password -AsPlainText -Force))

    # ==== 1. Internal switch + NAT (idempotent)
    Write-Host '==== Hyper-V switch and NAT'
    for ($attempt = 1; $attempt -le 3 -and -not (Get-VMSwitch -Name $switchName -ErrorAction SilentlyContinue); $attempt++) {
        try { New-VMSwitch -Name $switchName -SwitchType Internal -ErrorAction Stop | Out-Null }
        catch {
            if ($attempt -eq 3) { throw }
            Write-Warning "New-VMSwitch attempt $attempt failed: $($_.Exception.Message)"
            Start-Sleep -Seconds 30
        }
    }
    $hostAdapter = $null
    for ($i = 0; $i -lt 12 -and -not $hostAdapter; $i++) {
        $hostAdapter = Get-NetAdapter | Where-Object { $_.Name -eq "vEthernet ($switchName)" }
        if (-not $hostAdapter) { Start-Sleep -Seconds 5 }
    }
    if (-not $hostAdapter) { throw "Host adapter vEthernet ($switchName) not found" }
    if (-not (Get-NetIPAddress -InterfaceIndex $hostAdapter.ifIndex -IPAddress $hostIp -ErrorAction SilentlyContinue)) {
        New-NetIPAddress -IPAddress $hostIp -PrefixLength 24 -InterfaceIndex $hostAdapter.ifIndex | Out-Null
    }
    if (-not (Get-NetNat -Name $natName -ErrorAction SilentlyContinue)) {
        New-NetNat -Name $natName -InternalIPInterfaceAddressPrefix $natPrefix | Out-Null
    }

    # ==== 2. VM1 (idempotent)
    Write-Host '==== Creating VM1'
    if (-not (Test-Path $vm1VhdPath)) { throw "VM1 disk missing ($vm1VhdPath)" }
    $vm = Get-VM -Name $vmName -ErrorAction SilentlyContinue
    if (-not $vm) {
        $vm = New-VM -Name $vmName -Generation 1 -MemoryStartupBytes 4GB -VHDPath $vm1VhdPath `
                     -SwitchName $switchName -Path 'C:\VMs'
        Set-VMProcessor -VMName $vmName -Count 2
        Set-VMMemory -VMName $vmName -DynamicMemoryEnabled $false
        Set-VM -Name $vmName -AutomaticCheckpointsEnabled $false -AutomaticStartAction Start `
               -AutomaticStopAction ShutDown -CheckpointType Disabled
        Enable-VMIntegrationService -VMName $vmName -Name 'Guest Service Interface'
    }
    if ((Get-VM -Name $vmName).State -ne 'Running') { Start-VM -Name $vmName }

    # ==== 3. Wait for VM1 to finish setup and accept PowerShell Direct (bounded: 40 minutes)
    Write-Host '==== Waiting for VM1 (first boot runs Windows setup)'
    $deadline = (Get-Date).AddMinutes(40)
    $psDirectOk = $false
    while ((Get-Date) -lt $deadline -and -not $psDirectOk) {
        try {
            $name = Invoke-Command -VMName $vmName -Credential $vm1Cred -ScriptBlock { $env:COMPUTERNAME } -ErrorAction Stop
            if ($name -eq 'VM1') { $psDirectOk = $true }
        }
        catch { Start-Sleep -Seconds 20 }
    }
    if (-not $psDirectOk) { throw 'VM1 did not accept PowerShell Direct within 40 minutes' }

    Write-Host '==== Configuring VM1'
    Invoke-Command -VMName $vmName -Credential $vm1Cred -ErrorAction Stop -ArgumentList $vm1Ip, $hostIp, $vm1Dns -ScriptBlock {
        param($ip, $gateway, $dns)
        $ErrorActionPreference = 'Stop'

        # Static IP on the NAT network
        $adapter = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' } | Sort-Object ifIndex | Select-Object -First 1
        if (-not $adapter) { throw 'No network adapter is up in VM1' }
        if (-not (Get-NetIPAddress -InterfaceIndex $adapter.ifIndex -IPAddress $ip -ErrorAction SilentlyContinue)) {
            Get-NetIPAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
            Get-NetRoute -InterfaceIndex $adapter.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
                Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
            New-NetIPAddress -InterfaceIndex $adapter.ifIndex -IPAddress $ip -PrefixLength 24 -DefaultGateway $gateway | Out-Null
        }
        Set-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -ServerAddresses $dns

        # Azure Arc on a machine hosted in Azure: block the Azure IMDS endpoints
        # (learn.microsoft.com/azure/azure-arc/servers/plan-evaluate-on-azure-virtual-machine)
        if (-not (Get-NetFirewallRule -Name 'BlockAzureIMDS' -ErrorAction SilentlyContinue)) {
            New-NetFirewallRule -Name 'BlockAzureIMDS' -DisplayName 'Block access to Azure IMDS' -Enabled True `
                -Profile Any -Direction Outbound -Action Block -RemoteAddress '169.254.169.254', '169.254.169.253' | Out-Null
        }

        # No first-run pop-ups for the learner
        $edgePolicy = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
        New-Item -Path $edgePolicy -Force | Out-Null
        Set-ItemProperty -Path $edgePolicy -Name HideFirstRunExperience -Value 1 -Type DWord
        Get-ScheduledTask -TaskName 'ServerManager' -ErrorAction SilentlyContinue | Disable-ScheduledTask | Out-Null

        # Azure Portal shortcut (the guide: 'Click on the Azure Portal icon' inside VM1)
        $edge = Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'
        if (Test-Path $edge) {
            $shell = New-Object -ComObject WScript.Shell
            $link = $shell.CreateShortcut('C:\Users\Public\Desktop\Azure Portal.lnk')
            $link.TargetPath = $edge
            $link.Arguments = 'https://portal.azure.com'
            $link.IconLocation = "$edge,0"
            $link.Save()
        }
    }

    # ==== 4. Validation table
    Write-Host '==== Validation'
    $guest = Invoke-Command -VMName $vmName -Credential $vm1Cred -ErrorAction Stop -ScriptBlock {
        $internet = $false
        for ($i = 0; $i -lt 6 -and -not $internet; $i++) {
            try {
                $client = New-Object Net.Sockets.TcpClient
                $async = $client.BeginConnect('management.azure.com', 443, $null, $null)
                if ($async.AsyncWaitHandle.WaitOne(5000) -and $client.Connected) { $internet = $true }
                $client.Close()
            } catch { }
            if (-not $internet) { Start-Sleep -Seconds 10 }
        }
        [pscustomobject]@{
            Internet       = $internet
            ImdsBlocked    = [bool](Get-NetFirewallRule -Name 'BlockAzureIMDS' -ErrorAction SilentlyContinue)
            PortalShortcut = Test-Path 'C:\Users\Public\Desktop\Azure Portal.lnk'
        }
    }

    $vmNow = Get-VM -Name $vmName
    $heartbeat = (Get-VMIntegrationService -VMName $vmName -Name 'Heartbeat').PrimaryStatusDescription
    $checks = @(
        @{ Name = 'Hyper-V role';                    Ok = ((Get-WindowsFeature -Name Hyper-V).InstallState -eq 'Installed') },
        @{ Name = 'Hyper-V Manager shortcut';        Ok = (Test-Path (Join-Path $publicDesktop 'Hyper-V Manager.lnk')) },
        @{ Name = 'NAT network';                     Ok = [bool](Get-NetNat -Name $natName -ErrorAction SilentlyContinue) },
        @{ Name = 'VM1 running';                     Ok = ($vmNow.State -eq 'Running') },
        @{ Name = 'VM1 heartbeat';                   Ok = ($heartbeat -eq 'OK') },
        @{ Name = 'VM1 internet access';             Ok = $guest.Internet },
        @{ Name = 'VM1 Azure IMDS block';            Ok = $guest.ImdsBlocked },
        @{ Name = 'VM1 Azure Portal shortcut';       Ok = $guest.PortalShortcut },
        @{ Name = 'Azure credentials file';          Ok = (Test-Path 'C:\LabFiles\AzureCreds.txt') }
    )
    $checks | ForEach-Object { '{0,-28} {1}' -f $_.Name, $(if ($_.Ok) { 'Ready' } else { 'Not ready' }) } | Out-Host

    $failed = @($checks | Where-Object { -not $_.Ok })
    if ($failed.Count) {
        $ValidStatus  = 'Failed'
        $ValidMessage = ConvertTo-StatusText ('Validation failed: ' + (($failed | ForEach-Object { $_.Name }) -join ', '))
    }
    else {
        $ValidStatus  = 'Succeeded'
        $ValidMessage = 'Environment is validated and deployment is successful'
    }
}
catch {
    $ValidStatus  = 'Failed'
    $ValidMessage = ConvertTo-StatusText ('Logon task failed: ' + $_.Exception.Message)
    Write-Warning $ValidMessage
}

try { SetDeploymentStatus $ValidStatus $ValidMessage } catch { Write-Warning "SetDeploymentStatus failed: $($_.Exception.Message)" }
Start-Sleep 3

$Validstatus  = $ValidStatus
$Validmessage = $ValidMessage
try { CloudlabsManualAgent setStatus } catch { Write-Warning "setStatus failed: $($_.Exception.Message)" }
try { CloudlabsManualAgent Start }     catch { Write-Warning "agent Start failed: $($_.Exception.Message)" }

# ==== 5. Cleanup, also after a Failed status
Remove-Item $secretPath -Force -ErrorAction SilentlyContinue
Remove-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' -Name DefaultPassword -ErrorAction SilentlyContinue
Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' -Name AutoAdminLogon -Value '0' -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName 'Setup' -Confirm:$false -ErrorAction SilentlyContinue

Write-Host "Logon task completed in $([int]((Get-Date) - $start).TotalSeconds)s with status $ValidStatus"
Stop-Transcript
