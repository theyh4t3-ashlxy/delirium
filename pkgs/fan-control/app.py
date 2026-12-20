#!/usr/bin/env python3
import os
import sys

# keep imports sane when run directly from the source tree
_here = os.path.dirname(os.path.abspath(__file__))
if os.path.isdir(os.path.join(_here, "fanctl")):
    sys.path.insert(0, _here)

from fanctl.ui.window import main

if __name__ == "__main__":
    main()
