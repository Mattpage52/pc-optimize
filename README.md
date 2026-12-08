# pc-optimize

One-command Windows 10/11 cleanup and tune-up.

## Run it

Open PowerShell on any Windows PC and paste:

```powershell
irm https://raw.githubusercontent.com/Mattpage52/pc-optimize/main/Optimize-PC.ps1 | iex
```

It asks for admin rights, makes a restore point first, and logs everything to `Desktop\Optimize-PC-log.txt`. Stay at the PC for the first minute: it asks y or n for each startup app. Restart when it finishes.

## What it does

- Asks y or n for each other startup app and turns off the ones you pick; important ones (security, audio, touchpad, graphics and Bluetooth drivers, OneDrive) are kept on without asking
- Finds your graphics card and installs the NVIDIA, AMD or Intel driver app (or opens the official download page)
- GPU tuning: turns on windowed game optimizations and variable refresh rate, sets every game in Steam, Epic, Xbox and Riot folders to use the high-performance GPU, and prints the best AMD control panel settings
- NVIDIA cards: sets max performance power mode, low latency on, high-performance texture filtering and threaded optimization automatically, using NVIDIA Profile Inspector. To undo, open NVIDIA Control Panel > Manage 3D settings and click Restore.
- Clears temp files, the Windows Update download cache and the Recycle Bin
- Runs Disk Cleanup and cleans the old component store
- Turns on Storage Sense
- Repairs system files (DISM and SFC)
- Optimizes drives (TRIM on SSDs, defrag on HDDs)
- Sets the High performance power plan and turns hibernation off
- Turns on Game Mode and GPU scheduling, turns off background game recording
- Sets visual effects for performance and turns off tips and background apps
- Flushes the DNS cache
- Reports the biggest folders, RAM speed and drive health

Still by hand: turn on XMP/EXPO in BIOS, and keep the PC dusted.
