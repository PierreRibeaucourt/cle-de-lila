# One elevated session (one UAC click): resync the key from the image (19_sync_persist.py … clean, which
# waits for the plan made in WSL by 24_plan_full.py), then test the launcher's start mark on the real key
# (/firmware /test: writes the mark, reads it back, restores the sector). Logs in the scratchpad.
# (the exe is found by wildcard: Windows PowerShell 5.1 reads this BOM-less file as ANSI, which mangles "é")
param([string]$S, [string]$Python)
& $Python -I "$S\build\19_sync_persist.py" $S 1 clean
Start-Sleep 15  # Windows remounts the key's volumes after the new partition table
$p = Start-Process -FilePath (Get-ChildItem "$S\build\assets\*.exe" | Select-Object -First 1).FullName -ArgumentList '/firmware', '/test', "$S\exe_test3.log" -Wait -PassThru
Add-Content "$S\exe_test3.log" "exit code $($p.ExitCode)"
