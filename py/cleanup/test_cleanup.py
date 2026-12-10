#!/usr/bin/env python3
import sys
import shutil
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

from utils import get_free_space, gb, mb, dir_size, safe_path, run_command

# Get temp directory
import os
temp_dir = Path(os.environ.get('TEMP', r'C:\Users\Default\AppData\Local\Temp'))
localappdata = Path(os.environ.get('LOCALAPPDATA', r'C:\Users\Default\AppData\Local\Temp'))
systemroot = Path(os.environ.get('SYSTEMROOT', r'C:\Windows'))

with open('D:/DevOptimizer/logs/cleanup-output.txt', 'w') as f:
    f.write(f"=== Windows 11 Safe Cleanup ===\n")
    before = get_free_space('C:')
    f.write(f"C: free before: {gb(before):.2f} GB\n\n")
    
    total_freed = 0
    
    # Clean user temp
    f.write("[1] User temp\n")
    if temp_dir and temp_dir.exists():
        size = dir_size(temp_dir)
        for entry in temp_dir.iterdir():
            try:
                if entry.is_file():
                    entry.unlink(missing_ok=True)
                elif entry.is_dir():
                    shutil.rmtree(entry, ignore_errors=True)
            except: pass
        total_freed += size
        f.write(f"[1] User temp cleaned: -{mb(size):.1f} MB\n")
    
    # Clean Docker build cache
    f.write("\n[6] Docker cleanup\n")
    result = run_command(['docker', 'builder', 'prune', '-f'], timeout=60)
    if result.stdout:
        f.write(f"[6] Build cache pruned: {result.stdout.strip()}\n")
    
    result = run_command(['docker', 'image', 'prune', '-f'], timeout=60)
    if result.stdout:
        f.write(f"[6] Dangling images pruned: {result.stdout.strip()}\n")
    
    after = get_free_space('C:')
    f.write(f"\n=== Summary ===\n")
    f.write(f"C: free after: {gb(after):.2f} GB\n")
    f.write(f"Freed on C: {mb(after - before):.1f} MB\n")

print("Cleanup written to logs/cleanup-output.txt")