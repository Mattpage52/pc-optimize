<#
  Optimize-PC.ps1 - safe all-round Windows 10/11 tune-up
  Run in any PowerShell window:
    irm https://raw.githubusercontent.com/Mattpage52/pc-optimize/main/Optimize-PC.ps1 | iex
  Makes a restore point first. Logs to Desktop\Optimize-PC-log.txt
#>
$url = 'https://raw.githubusercontent.com/Mattpage52/pc-optimize/main/Optimize-PC.ps1'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if(-not $isAdmin){
  Write-Host "Asking for admin rights..." -ForegroundColor Yellow
  Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-Command',"irm $url | iex; Read-Host 'Press Enter to close'"
  return
}
$ErrorActionPreference = 'Continue'
$log = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Optimize-PC-log.txt'
Start-Transcript -Path $log -Append | Out-Null
function Step($t){ Write-Host "`n=== $t ===" -ForegroundColor Cyan }
$sys = $env:SystemDrive
$freeBefore = (Get-PSDrive $sys.TrimEnd(':')).Free

Step "Restore point"
try { Enable-ComputerRestore -Drive "$sys\"; Checkpoint-Computer -Description "Before Optimize-PC" -RestorePointType MODIFY_SETTINGS; "Restore point made." }
catch { Write-Warning "Restore point skipped: $($_.Exception.Message)" }

Step "Temp files"
$paths = @("$env:TEMP\*", "$env:windir\Temp\*", "$env:windir\Prefetch\*",
           "$env:LOCALAPPDATA\Microsoft\Windows\INetCache\*",
           "$env:LOCALAPPDATA\CrashDumps\*", "$env:ProgramData\Microsoft\Windows\WER\*")
foreach($p in $paths){ Remove-Item $p -Recurse -Force -ErrorAction SilentlyContinue }
"Temp folders cleared."

Step "Windows Update cache"
Stop-Service wuauserv,bits -Force -ErrorAction SilentlyContinue
Remove-Item "$env:windir\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
Start-Service wuauserv,bits -ErrorAction SilentlyContinue
"Update download cache cleared."

Step "Disk Cleanup (system files)"
$vc = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
Get-ChildItem $vc | ForEach-Object { New-ItemProperty $_.PSPath -Name StateFlags0099 -Value 2 -PropertyType DWord -Force -ErrorAction SilentlyContinue | Out-Null }
Start-Process cleanmgr.exe -ArgumentList '/sagerun:99' -Wait
"Disk Cleanup done."

Step "Old component store (WinSxS)"
DISM /Online /Cleanup-Image /StartComponentCleanup

Step "Recycle Bin"
Clear-RecycleBin -Force -ErrorAction SilentlyContinue; "Emptied."

Step "Storage Sense on"
$ss='HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy'
New-Item $ss -Force | Out-Null
Set-ItemProperty $ss -Name '01' -Value 1 -Type DWord; "Storage Sense enabled."

Step "Repair system files"
DISM /Online /Cleanup-Image /RestoreHealth
sfc /scannow

Step "Drive optimize (TRIM on SSD, defrag on HDD)"
Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' } | ForEach-Object {
  Optimize-Volume -DriveLetter $_.DriveLetter -Verbose -ErrorAction SilentlyContinue }

Step "Power plan: High performance"
$hp = powercfg /list | Select-String 'High performance'
if(-not $hp){ powercfg -duplicatescheme 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c | Out-Null }
powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
powercfg /hibernate off   # frees hiberfil.sys space (disables Fast Startup too)
"High performance active, hibernation off."

Step "Gaming settings"
New-Item 'HKCU:\Software\Microsoft\GameBar' -Force | Out-Null
Set-ItemProperty 'HKCU:\Software\Microsoft\GameBar' -Name AutoGameModeEnabled -Value 1 -Type DWord
New-Item 'HKCU:\System\GameConfigStore' -Force | Out-Null
Set-ItemProperty 'HKCU:\System\GameConfigStore' -Name GameDVR_Enabled -Value 0 -Type DWord
New-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Force -ErrorAction SilentlyContinue | Out-Null
New-Item 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Force | Out-Null
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -Value 2 -Type DWord
"Game Mode on, background game recording off, GPU scheduling on (after reboot)."

Step "Visual effects: best performance, keep smooth fonts"
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' -Name VisualFXSetting -Value 2 -Type DWord -ErrorAction SilentlyContinue
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name FontSmoothing -Value 2

Step "Background apps and tips off"
$cdm='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
'SubscribedContent-338388Enabled','SubscribedContent-338389Enabled','SystemPaneSuggestionsEnabled','SilentInstalledAppsEnabled' |
  ForEach-Object { Set-ItemProperty $cdm -Name $_ -Value 0 -Type DWord -ErrorAction SilentlyContinue }
New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' -Force | Out-Null
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' -Name GlobalUserDisabled -Value 1 -Type DWord

Step "Network refresh"
ipconfig /flushdns | Out-Null; "DNS cache flushed."

Step "Report: startup apps (turn these off by hand in Task Manager > Startup)"
Get-CimInstance Win32_StartupCommand | Select-Object Name, Location | Format-Table -AutoSize

Step "Report: biggest folders in your user profile"
Get-ChildItem $env:USERPROFILE -Directory -ErrorAction SilentlyContinue | ForEach-Object {
  $s = (Get-ChildItem $_.FullName -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
  [pscustomobject]@{Folder=$_.Name; GB=[math]::Round($s/1GB,2)} } | Sort-Object GB -Descending | Select-Object -First 8 | Format-Table -AutoSize

Step "Report: RAM speed (if below the stick's rating, turn on XMP/EXPO in BIOS)"
Get-CimInstance Win32_PhysicalMemory | Select-Object Manufacturer, @{n='GB';e={$_.Capacity/1GB}}, Speed, ConfiguredClockSpeed | Format-Table -AutoSize

Step "Report: drive health"
Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, @{n='GB';e={[math]::Round($_.Size/1GB)}} | Format-Table -AutoSize

$freed = ((Get-PSDrive $sys.TrimEnd(':')).Free - $freeBefore)/1GB
Write-Host ("`nDone. Freed about {0:N1} GB on {1}. Restart to finish." -f $freed, $sys) -ForegroundColor Green
Write-Host "Still by hand: update GPU driver, turn on XMP/EXPO, dust and thermal paste."
Stop-Transcript | Out-Null
