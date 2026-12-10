#!/usr/bin/env python3
"""Run win11-safe-cleanup"""

import asyncio
import sys
sys.path.insert(0, 'py')

from devoptimizer_cli.commands.cleanup.cleanup import run

result = asyncio.run(run({'dry_run': False, 'json_output': False}))
print(result.stdout)
if result.stderr:
    print(result.stderr, file=sys.stderr)
print('Exit code:', result.exit_code)