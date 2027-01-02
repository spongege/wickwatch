#!/bin/bash
set -euo pipefail

directory=$1
for name in panel.png panel-en.png; do
    image="$directory/$name"
    if [[ ! -s "$image" ]]; then
        echo "Missing or empty Session screenshot: $image" >&2
        exit 1
    fi
    # The real controls window is 436 by 548 points on both standard and Retina displays.
    properties=$(sips -g format -g pixelWidth -g pixelHeight "$image")
    echo "$properties"
    if ! awk '
        $1 == "format:" { format = $2 }
        $1 == "pixelWidth:" { width = $2 }
        $1 == "pixelHeight:" { height = $2 }
        END { exit !(format == "png" && ((width == 436 && height == 548) || (width == 872 && height == 1096))) }
    ' <<< "$properties"; then
        echo "Unexpected Session screenshot format or dimensions: $image" >&2
        exit 1
    fi
done
if cmp -s "$directory/panel.png" "$directory/panel-en.png"; then
    echo "The two localized Session screenshots are identical" >&2
    exit 1
fi
