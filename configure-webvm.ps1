param (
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
    $vmAdminUsername,
 
    [string]
    $adminPassword,
 
    [string]
    $trainerUserName,
 
    [string]
    $trainerUserPassword
)

Start-Transcript -Path C:\WindowsAzure\Logs\CloudLabsCustomScriptExtension.txt -Append

$vmAdminUsername="demouser"
$trainerUserName="trainer"
$trainerUserPassword="$adminPassword"


[Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls
[Net.ServicePointManager]::SecurityProtocol = "tls12, tls11, tls"
 
#Import Common Functions
$path = pwd
$path=$path.Path
$commonscriptpath = "$path" + "\cloudlabs-common\cloudlabs-windows-functions.ps1"
. $commonscriptpath
#Installing Modern VM Validator
InstallModernVmValidator
 
CreateCredFile $AzureUserName $AzurePassword $AzureTenantID $AzureSubscriptionID $DeploymentID

Enable-CloudLabsEmbeddedShadow $vmAdminUsername $trainerUserName $trainerUserPassword

az provider register --namespace "Microsoft.LoadTestService"

#Reset VM password to update it to random password, it is a custom image based VM
net user $adminUsername $adminPassword

# Dowload logon task file
$WebClient = New-Object System.Net.WebClient
$WebClient.DownloadFile("https://raw.githubusercontent.com/himanshumalik-spektra/template-test/azure-catalyst-day1/logontask.ps1", "C:\LabFiles\logontask.ps1")

$LabFilesDirectory = "C:\LabFiles"

choco install self-hosted-integration-runtime --force

#Enable Autologon
$AutoLogonRegPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
Set-ItemProperty -Path $AutoLogonRegPath -Name "AutoAdminLogon" -Value "1" -type String
Set-ItemProperty -Path $AutoLogonRegPath -Name "DefaultUsername" -Value "$($env:ComputerName)\demouser" -type String
Set-ItemProperty -Path $AutoLogonRegPath -Name "DefaultPassword" -Value $adminPassword -type String
Set-ItemProperty -Path $AutoLogonRegPath -Name "AutoLogonCount" -Value "1" -type DWord

# Scheduled Task
$Trigger = New-ScheduledTaskTrigger -AtLogOn
$User = "$($env:ComputerName)\demouser"
$Action = New-ScheduledTaskAction -Execute "C:\Windows\System32\WindowsPowerShell\v1.0\Powershell.exe" -Argument "-executionPolicy Unrestricted -File $LabFilesDirectory\logontask.ps1"
Register-ScheduledTask -TaskName "Setup" -Trigger $Trigger -User $User -Action $Action -RunLevel Highest -Force

# Logon task: create the Lab 2 DC2 server inventory (Contoso-DC2-Inventory.csv) in C:\LabFiles
$DC2CsvScript = @'
Start-Transcript -Path C:\WindowsAzure\Logs\dc2csvlogontask.txt -Append
$csvPath = "C:\LabFiles\Contoso-DC2-Inventory.csv"
if (-not (Test-Path $csvPath)) {
    New-Item -ItemType Directory -Path "C:\LabFiles" -Force | Out-Null
    $lines = @(
        '*Server name,IP addresses,*Cores,*Memory (In MB),*OS name,OS version,OS architecture,Server type,Hypervisor,CPU utilization percentage,Memory utilization percentage,Network adapters,Network In throughput,Network Out throughput,Boot type,Number of disks,Storage in use (In GB),Disk 1 size (In GB),Disk 1 read throughput (MB per second),Disk 1 write throughput (MB per second),Disk 1 read ops (operations per second),Disk 1 write ops (operations per second),Disk 2 size (In GB),Disk 2 read throughput (MB per second),Disk 2 write throughput (MB per second),Disk 2 read ops (operations per second),Disk 2 write ops (operations per second)',
        'dc2-hrweb01.contoso.local,10.20.1.11,2,8192,Microsoft Windows Server 2016 (64-bit),10.0.14393,x64,Virtual,Hyper-V,22,41,1,2,3,BIOS,1,48,127,4,2,60,35,,,,,',
        'dc2-hrsql01.contoso.local,10.20.1.12,8,32768,Microsoft Windows Server 2019 (64-bit),10.0.17763,x64,Virtual,Hyper-V,38,72,1,6,4,UEFI,2,410,127,6,4,90,60,512,25,18,420,310',
        'dc2-finapp01.contoso.local,10.20.2.21,4,16384,Microsoft Windows Server 2012 R2 (64-bit),6.3.9600,x64,Virtual,Hyper-V,31,55,1,4,3,BIOS,1,70,127,5,3,70,45,,,,,',
        'dc2-findb01.contoso.local,10.20.2.22,4,16384,Red Hat Enterprise Linux 8,8.6,x64,Virtual,Hyper-V,27,63,1,5,3,UEFI,2,280,64,3,2,40,30,256,20,15,350,260',
        'dc2-jump01.contoso.local,10.20.9.5,2,4096,Microsoft Windows Server 2012 R2 (64-bit),6.3.9600,x64,Virtual,Hyper-V,6,30,1,1,1,BIOS,1,35,127,1,1,15,10,,,,,',
        'dc2-print01.contoso.local,10.20.9.6,2,4096,Microsoft Windows Server 2008 R2 (64-bit),6.1.7601,x64,Physical,,4,22,1,1,1,BIOS,1,40,250,1,1,10,8,,,,,'
    )
    # UTF-8 with BOM and CRLF line endings, the same format as the Azure Migrate import template
    [System.IO.File]::WriteAllText($csvPath, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($true)))
}
if (Test-Path $csvPath) {
    Unregister-ScheduledTask -TaskName "CreateDC2Inventory" -Confirm:$false
}
Stop-Transcript
'@
New-Item -ItemType Directory -Path $LabFilesDirectory -Force | Out-Null
Set-Content -Path "$LabFilesDirectory\create-dc2-inventory.ps1" -Value $DC2CsvScript -Encoding UTF8
$DC2CsvTrigger = New-ScheduledTaskTrigger -AtLogOn
$DC2CsvAction = New-ScheduledTaskAction -Execute "C:\Windows\System32\WindowsPowerShell\v1.0\Powershell.exe" -Argument "-executionPolicy Unrestricted -File $LabFilesDirectory\create-dc2-inventory.ps1"
Register-ScheduledTask -TaskName "CreateDC2Inventory" -Trigger $DC2CsvTrigger -User $User -Action $DC2CsvAction -RunLevel Highest -Force

# Install Hyper-V and reboot
Write-Header "Installing Hyper-V"
Enable-WindowsOptionalFeature -Online -FeatureName Containers -All -NoRestart
Enable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -NoRestart
Install-WindowsFeature -Name Hyper-V -IncludeAllSubFeature -IncludeManagementTools -Restart

Stop-Transcript
Restart-Computer -Force 
