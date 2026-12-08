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

Step "Startup apps (you pick, y = turn off at startup)"
Write-Host "Important ones (security, audio, touchpad, drivers, OneDrive) are kept on and not asked about." -ForegroundColor Yellow
$approved = @{
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32'
}
$off = [byte[]](3,0,0,0,0,0,0,0,0,0,0,0)
$items = @()
foreach($k in $approved.Keys){
  if(Test-Path $k){ (Get-Item $k).Property | ForEach-Object { $items += [pscustomobject]@{Name=$_; Cmd=(Get-ItemProperty $k).$_; Approved=$approved[$k]} } } }
foreach($f in @([Environment]::GetFolderPath('Startup'), [Environment]::GetFolderPath('CommonStartup'))){
  Get-ChildItem $f -File -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini' | ForEach-Object {
    $root = if($f -like "$env:ProgramData*"){'HKLM'}else{'HKCU'}
    $items += [pscustomobject]@{Name=$_.Name; Cmd=$_.FullName; Approved="${root}:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder"} } }
# Never offered: security, audio, input, display and drive drivers
$keep = 'SecurityHealth|Windows ?Defender|MsMpEng|Malwarebytes|mbam|Norton|McAfee|Avast|AVG|Bitdefender|Kaspersky|ESET|egui|Sophos|Webroot|Avira|' +
        'Realtek|RtkAud|RAVCpl|RtHDVCpl|Waves|MaxxAudio|Nahimic|Dolby|Conexant|SmartAudio|' +
        'Synaptics|SynTP|ETDCtrl|ElanTech|AlpsAlpine|Precision ?Touch|' +
        'igfx|Intel.*Graphics|IAStor|NVIDIA|NvBackend|nvtray|RadeonSoftware|AMD.*(Software|Crash)|' +
        'Bluetooth|BTTray|Wacom|HotKey|OneDrive'
$skipped = $items | Where-Object { ($_.Name + ' ' + $_.Cmd) -match $keep }
$items = @($items | Where-Object { ($_.Name + ' ' + $_.Cmd) -notmatch $keep })
if($skipped){ "Kept on without asking: " + (($skipped.Name) -join ', ') }
if(-not $items){ "No other startup apps to ask about." }
foreach($i in $items){
  Write-Host "`n$($i.Name)" -ForegroundColor White; Write-Host "  $($i.Cmd)" -ForegroundColor DarkGray
  if((Read-Host "  Turn off at startup? (y/N)") -match '^y'){
    New-Item $i.Approved -Force -ErrorAction SilentlyContinue | Out-Null
    Set-ItemProperty $i.Approved -Name $i.Name -Value $off -Type Binary
    "  Off. (Turn it back on in Task Manager > Startup apps.)" } }

Step "Graphics driver"
$gpus = (Get-CimInstance Win32_VideoController).Name -join ' | '
"Found: $gpus"
function Try-Winget($ids, $page){
  if(Get-Command winget -ErrorAction SilentlyContinue){
    foreach($id in $ids){
      Write-Host "Installing $id ..."
      winget install --id $id -e --silent --accept-package-agreements --accept-source-agreements
      if($LASTEXITCODE -eq 0){ "Installed $id. Open it and click Download/Install on the newest driver."; return } } }
  Write-Host "Couldn't install it automatically. Opening the official download page." -ForegroundColor Yellow
  Start-Process $page }
if($gpus -match 'NVIDIA'){ Try-Winget @('Nvidia.NVIDIAApp','Nvidia.GeForceExperience') 'https://www.nvidia.com/en-us/software/nvidia-app/' }
elseif($gpus -match 'AMD|Radeon'){ Try-Winget @('AMD.AMDSoftwareCloudEdition','AMD.AMDSoftware') 'https://www.amd.com/en/support/download/drivers.html' }
elseif($gpus -match 'Intel'){ Try-Winget @('Intel.IntelDriverAndSupportAssistant') 'https://www.intel.com/content/www/us/en/support/detect.html' }
else { "No NVIDIA, AMD or Intel graphics found; skipping." }

Step "GPU tuning (Windows side)"
$dx='HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
New-Item $dx -Force | Out-Null
Set-ItemProperty $dx -Name DirectXUserGlobalSettings -Value 'SwapEffectUpgradeEnable=1;VRROptimizeEnable=1;' -Type String
"Windowed game optimizations and variable refresh rate on."
$libs = @("${env:ProgramFiles(x86)}\Steam\steamapps\common", "$env:ProgramFiles\Epic Games", "C:\XboxGames", "$env:ProgramFiles\Riot Games")
$libs += Get-PSDrive -PSProvider FileSystem | ForEach-Object { "$($_.Root)SteamLibrary\steamapps\common" }
$n=0
foreach($l in ($libs | Select-Object -Unique)){ if(Test-Path $l){
  Get-ChildItem $l -Recurse -Filter *.exe -Depth 3 -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -notmatch 'unins|setup|crash|redist|vc_|dxsetup|launcher|helper|report|install' -and $_.Length -gt 1MB } |
    ForEach-Object { Set-ItemProperty $dx -Name $_.FullName -Value 'GpuPreference=2;' -Type String; $n++ } } }
"Set $n game programs to always use the high-performance GPU."
if($gpus -match 'NVIDIA'){
  try {
    $npi = Join-Path $env:TEMP 'npi'
    New-Item $npi -ItemType Directory -Force | Out-Null
    Invoke-WebRequest 'https://github.com/Orbmu2k/nvidiaProfileInspector/releases/latest/download/nvidiaProfileInspector.zip' -OutFile "$npi\npi.zip" -UseBasicParsing
    Expand-Archive "$npi\npi.zip" -DestinationPath $npi -Force
    $sets = @(
      @(274197361, 1),   # Power management mode: Prefer maximum performance
      @(8102046,   1),   # Low Latency Mode: On (1 pre-rendered frame)
      @(13510289, 20),   # Texture filtering - Quality: High performance
      @(549528094, 1)    # Threaded optimization: On
    )
    $xml = '<?xml version="1.0" encoding="utf-16"?><ArrayOfProfile><Profile><ProfileName>Base Profile</ProfileName><Executeables /><Settings>'
    foreach($x in $sets){ $xml += "<ProfileSetting><SettingNameInfo> </SettingNameInfo><SettingID>$($x[0])</SettingID><SettingValue>$($x[1])</SettingValue><ValueType>Dword</ValueType></ProfileSetting>" }
    $xml += '</Settings></Profile></ArrayOfProfile>'
    [IO.File]::WriteAllText("$npi\optimize.nip", $xml, [Text.Encoding]::Unicode)
    Start-Process "$npi\nvidiaProfileInspector.exe" -ArgumentList '-silentImport', "`"$npi\optimize.nip`"" -Wait
    "NVIDIA set: max performance power, low latency on, high-performance texture filtering, threaded optimization on."
    "To undo: NVIDIA Control Panel > Manage 3D settings > Restore."
  } catch {
    Write-Warning "Couldn't apply NVIDIA settings automatically: $($_.Exception.Message)"
    Write-Host "Set by hand in NVIDIA Control Panel > Manage 3D settings: Power management = Prefer maximum performance, Low Latency = On, Texture filtering quality = High performance, Threaded optimization = On" -ForegroundColor Yellow
  }
  Write-Host "If the monitor supports it, turn on G-SYNC in NVIDIA Control Panel > Display." -ForegroundColor Yellow
} elseif($gpus -match 'AMD|Radeon'){
  Write-Host "In AMD Software > Gaming > Graphics, pick the 'eSports' profile, then:" -ForegroundColor Yellow
  " Radeon Anti-Lag: On   |   Radeon Boost: On (optional)   |   FreeSync: On in Display"
}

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
Write-Host "Still by hand: turn on XMP/EXPO in BIOS, dust and thermal paste."
Stop-Transcript | Out-Null
