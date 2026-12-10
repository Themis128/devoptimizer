Set args = WScript.Arguments
Dim cmd
cmd = "schtasks.exe /Create /TN ""DevOptimizer\DeepClean-Elevated"" /XML ""D:\DevOptimizer\deepclean-final.xml"" /F"
Set sh = CreateObject("WScript.Shell")
sh.Run cmd, 0, True
WScript.Echo "Register command complete"