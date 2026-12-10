Set sh = CreateObject("WScript.Shell")
Dim fso, outFile
Set fso = CreateObject("Scripting.FileSystemObject")
Set outFile = fso.OpenTextFile("D:\DevOptimizer\task-status.txt", 2, True)
sh.Run "schtasks.exe /Query /TN ""DevOptimizer\DeepClean-Elevated"" /V > D:\DevOptimizer\task-status.txt 2>&1", 0, True
outFile.Close
WScript.Echo "Query complete"