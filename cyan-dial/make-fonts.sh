#!/bin/bash
# Makes the Garmin fonts and app icon for this dial from the Black Ops One font file.
# Last two numbers: how much thinner the letters are, and how much narrower the cuts inside them are (in pixels).
set -e
cd "$(dirname "$0")"
TTF=../fonts-src/BlackOpsOne-Regular.ttf
swift -O ../tools/makefont.swift font $TTF 80 "0123456789:" resources/fonts time 1.5 0.5
swift -O ../tools/makefont.swift font $TTF 28 " 0123456789.:%-°/ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz" resources/fonts small 0.6 0.25
swift -O ../tools/makefont.swift icon $TTF resources/drawables/launcher_icon.png
