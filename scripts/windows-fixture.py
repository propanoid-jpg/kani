# Copyright Kani Contributors
# SPDX-License-Identifier: Apache-2.0 OR MIT
"""Prepare a private Kani installation for a native Windows tool replacement."""

import os
from pathlib import Path
import shutil
import subprocess
import sys


def main(destination, tool):
    # Windows searches beside kani.exe before PATH. Never modify the original
    # bundle, even when fixtures run concurrently.
    bundle = Path(shutil.which("kani.exe")).parent.parent
    destination = destination.resolve()
    name = tool + ".exe"
    copy = os.link if bundle.drive == destination.drive else shutil.copyfile
    shutil.copytree(bundle, destination, copy_function=copy,
                    ignore=shutil.ignore_patterns(name))
    subprocess.run(["rustc", "--edition=2024", Path(__file__).with_suffix(".rs"),
                    "-o", destination / "bin" / name], check=True)


if __name__ == "__main__":
    main(Path(sys.argv[1]), sys.argv[2])
