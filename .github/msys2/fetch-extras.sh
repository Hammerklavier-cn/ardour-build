#!/usr/bin/env bash
# Download the extra programs and content that the official Windows package
# bundles too: the video tools harvid and xjadeo, the bundled media, and the
# Harrison LV2 plugins. Run this before package.sh and point
# ARDOUR_EXTRAS_DIR at the download directory.
#
# Environment:
#   ARDOUR_EXTRAS_DIR  download directory (Windows path, forward slashes)
#
# Files that are already there are not downloaded again.
set -euo pipefail

: "${ARDOUR_EXTRAS_DIR:?set ARDOUR_EXTRAS_DIR to the download directory, e.g. C:/out/extras}"

mkdir -p "$ARDOUR_EXTRAS_DIR"
cd "$ARDOUR_EXTRAS_DIR"

fetch () {
	# fetch <file> <url>
	if [ -s "$1" ]; then
		return 0
	fi
	curl -fsSL --retry 3 -o "$1.part" "$2"
	mv "$1.part" "$1"
}

video_tools=https://ardour.org/files/video-tools
harvid_version="$(curl -fsSL --retry 3 "$video_tools/harvid_version.txt")"
xjadeo_version="$(curl -fsSL --retry 3 "$video_tools/xjadeo_version.txt")"

fetch "harvid_w64-$harvid_version.tar.xz" "$video_tools/harvid_w64-$harvid_version.tar.xz"
fetch "xjadeo_w64-$xjadeo_version.tar.xz" "$video_tools/xjadeo_w64-$xjadeo_version.tar.xz"
fetch ArdourBundledMedia.zip http://stuff.ardour.org/loops/ArdourBundledMedia.zip
fetch harrison_lv2s-n.w64.zip https://builder.harrisonconsoles.com/pub/dsp/harrison_lv2s-n.w64.zip

cat > versions.txt <<EOF
harvid $harvid_version
xjadeo $xjadeo_version
Ardour bundled media (from stuff.ardour.org, no version number)
Harrison LV2 plugins $(unzip -p harrison_lv2s-n.w64.zip .harrison_version.txt 2> /dev/null || echo unknown)
EOF
