Set sh = CreateObject("WScript.Shell")
sh.Run "schtasks.exe /Query /TN ""DevOptimizer\DeepClean-Elevated"" > D:\DevOptimizer\task-status.txt 2>&1", 0, True
WScript.Echo "Query complete"