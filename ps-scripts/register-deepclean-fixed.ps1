# DeepClean-Elevated Task Registration Script (Fixed)
# Deletes existing task and creates new one with correct settings

Write-Host "Deleting existing task..."
schtasks /Delete /TN "DevOptimizer\DeepClean-Elevated" /F

Write-Host "Registering new task with correct settings..."
schtasks /Create /TN "DevOptimizer\DeepClean-Elevated" /XML "D:\DevOptimizer\deepclean-final.xml" /F

Write-Host "Task registration complete."
schtasks /Query /TN "DevOptimizer\DeepClean-Elevated" /V