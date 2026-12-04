"""Measure release scanner against fresh private fixtures; only remove the temporary tree."""
import os
import subprocess
import tempfile
from pathlib import Path
import sys

binary = Path(sys.argv[1]).resolve()
sizes = [int(n) for n in sys.argv[2:]] or [1000, 10000, 100000]
with tempfile.TemporaryDirectory(prefix="diskscope-bench-") as tmp:
    root = Path(tmp).resolve()
    count = 0
    for total in sorted(sizes):
        while count < total:
            folder = root / f"batch-{count // 500:05}"
            folder.mkdir(exist_ok=True)
            for i in range(count, min(total, count + 500)):
                with (folder / f"item-{i:07}.txt").open("xb") as stream:
                    if i % 100 == 0:
                        stream.write(b"metadata fixture\n")
            count = min(total, count + 500)
        result = subprocess.run(["/usr/bin/time", "-l", binary, root], capture_output=True, text=True, check=True)
        print(result.stdout.strip(), flush=True)
        print("\n".join(line.strip() for line in result.stderr.splitlines()
                        if any(x in line for x in (" real ", "maximum resident set size", "peak memory footprint"))), flush=True)
