#!/bin/bash
# Builds the watch face.
#   ./build.sh          build only
#   ./build.sh sim      build and show it in the Garmin simulator
#   ./build.sh watch    build and copy it onto the watch (plug the watch in when asked)
set -e
cd "$(dirname "$0")"
export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"

# The kit chosen in Garmin's SDK Manager
SDK="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
KEY="$HOME/.connectiq/developer_key.der"

mkdir -p bin
"$SDK/bin/monkeyc" -f monkey.jungle -d fr165m -o bin/CyanDial.prg -y "$KEY" -r -w

if [ "$1" = "sim" ]; then
    open "$SDK/bin/ConnectIQ.app"
    sleep 4
    "$SDK/bin/monkeydo" bin/CyanDial.prg fr165m > bin/simulator.log 2>&1 &
fi

if [ "$1" = "watch" ]; then
    # Wait until the watch shows up in file-copy mode.
    # 20817 is the USB number of the Forerunner 165 Music in that mode.
    echo "Waiting for the watch. Unplug it and plug it back in now..."
    FOUND=no
    for i in $(seq 1 180); do
        if ioreg -p IOUSB -l -w0 | grep -q '"idProduct" = 20817'; then
            FOUND=yes
            break
        fi
        sleep 1
    done
    if [ "$FOUND" = "no" ]; then
        echo "Watch not found."
        exit 1
    fi

    # macOS's photo import service grabs the watch, so stop it first
    pkill -x ptpcamerad || true
    sleep 1
    # 16777226 is the number of the watch's GARMIN/Apps folder (found with: mtp-folders)
    mtp-sendfile bin/CyanDial.prg 16777226/CyanDial.prg > bin/copy.log 2>&1 || true
    if grep -q -i "error sending\|no devices\|could not be found" bin/copy.log; then
        echo "Copy failed:"
        grep -v -E "association type|UNKNOWN|Please report|UTF-8|diacritics|en_US" bin/copy.log
        exit 1
    fi
    echo "Done. Unplug the watch, then pick 'Cyan Dial' as your watch face."
fi
