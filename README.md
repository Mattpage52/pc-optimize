# pc-optimize

One-command Windows 10/11 cleanup and tune-up.

## Run it

Open PowerShell on any Windows PC and paste:

```powershell
irm https://raw.githubusercontent.com/Mattpage52/pc-optimize/main/Optimize-PC.ps1 | iex
```

It asks for admin rights, makes a restore point first, and logs everything to `Desktop\Optimize-PC-log.txt`. Restart when it finishes.

## What it does

- Clears temp files, the Windows Update download cache and the Recycle Bin
- Runs Disk Cleanup and cleans the old component store
- Turns on Storage Sense
- Repairs system files (DISM and SFC)
- Optimizes drives (TRIM on SSDs, defrag on HDDs)
- Sets the High performance power plan and turns hibernation off
- Turns on Game Mode and GPU scheduling, turns off background game recording
- Sets visual effects for performance and turns off tips and background apps
- Flushes the DNS cache
- Reports startup apps, the biggest folders, RAM speed and drive health

Still by hand: update the GPU driver, turn on XMP/EXPO in BIOS, and keep the PC dusted.
