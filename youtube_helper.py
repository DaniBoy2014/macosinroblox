#!/usr/bin/env python3
"""The YouTube helper is now the PC helper, macos_helper.py (it also shows your
battery and Wi-Fi in macOS and runs Safari). This file just starts it, so
"python youtube_helper.py" keeps working."""

import os
import runpy
import sys

here = os.path.dirname(os.path.abspath(__file__))
helper = os.path.join(here, "macos_helper.py")
if not os.path.isfile(helper):
    sys.exit("macos_helper.py isn't next to this file. Get it from "
             "https://github.com/DaniBoy2014/macosinroblox and run:  python macos_helper.py")
runpy.run_path(helper, run_name="__main__")
