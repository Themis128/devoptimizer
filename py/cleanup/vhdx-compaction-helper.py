#!/usr/bin/env python3
"""Helper script for VHDX compaction with proper console output handling."""
import subprocess
import os
import sys

# Log file
log_path = "D:/DevOptimizer/logs/vhdx-compact-log.txt"
log = open(log_path, "w")

def log_print(msg):
    print(msg)
    print(msg, file=log)

try:
    # Check Docker service
    log_print("Checking Docker service...")
    result = subprocess.run(["powershell", "-Command", "Get-Service com.docker.service"], capture_output=True, text=True)
    log_print(result.stdout)
    if result.stderr:
        log_print(result.stderr)

    # Stop Docker service
    log_print("\nStopping Docker service...")
    result = subprocess.run(["powershell", "-Command", "Stop-Service com.docker.service -Force"], capture_output=True, text=True)
    log_print(result.stdout)
    if result.stderr:
        log_print(result.stderr)

    # Shutdown WSL
    log_print("\nShutting down WSL...")
    result = subprocess.run(["wsl", "--shutdown"], capture_output=True, text=True)
    log_print("WSL shutdown: " + ("success" if result.returncode == 0 else "failed"))

    # Check file size before
    vhdx_path = r"C:\Users\tbaltzakis\AppData\Local\Docker\wsl\disk\docker_data.vhdx"
    import pathlib
    size_before = os.path.getsize(vhdx_path)
    log_print(f"\nVHDX size before: {size_before / (1024**3):.2f} GB")

    # Optimize-VHD
    log_print(f"\nOptimizing {vhdx_path}...")
    result = subprocess.run(
        ["powershell", "-Command", f"Optimize-VHD -Path '{vhdx_path}' -Mode Full -Verbose"],
        capture_output=True, text=True
    )
    log_print(result.stdout)
    if result.stderr:
        log_print(result.stderr)

    # Check file size after
    size_after = os.path.getsize(vhdx_path)
    freed = (size_before - size_after) / (1024**3)
    log_print(f"\nVHDX size after: {size_after / (1024**3):.2f} GB")
    log_print(f"Freed: {freed:.2f} GB")

finally:
    log.close()
    print(f"\nDone. Log written to {log_path}")