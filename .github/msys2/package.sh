#!/usr/bin/env bash
# Collect an installed Ardour tree into a standalone, relocatable folder and
# zip it. Run inside an "MSYS2 UCRT64" shell, after build.sh.
#
# Environment:
#   ARDOUR_PREFIX    install prefix used by build.sh (Windows path, forward slashes)
#   ARDOUR_OUT_DIR   directory that receives the folder and the zip (Windows path)
#   ARDOUR_NAME      folder and zip name, without ".zip"
#                    (default: Ardour-<version>-w64-ucrt64-unofficial)
#   DEPPACK          dep-pack executable (default: dep-pack from PATH)
#   PYTHON           native Python used to create the zip (default: /ucrt64/bin/python)
#   ARDOUR_EXTRAS_DIR  optional: directory filled by fetch-extras.sh. When set,
#                    the video tools, the bundled media and the Harrison LV2
#                    plugins are added to the package.
#
# Layout (same as the official Windows package):
#   bin/                 Ardour exe, its DLLs and helper programs
#   lib/ardour9/         backends, panners, control surfaces, LV2 plugins
#   lib/gtk-2.0/engines/ the clearlooks theme engine
#   share/               ardour9 resources and translations
#   video/               harvid and xjadeo (with ARDOUR_EXTRAS_DIR)
set -euo pipefail

: "${ARDOUR_PREFIX:?set ARDOUR_PREFIX to the install prefix, e.g. C:/out/inst}"
: "${ARDOUR_OUT_DIR:?set ARDOUR_OUT_DIR to the output directory, e.g. C:/out}"
: "${DEPPACK:=dep-pack}"
: "${PYTHON:=/ucrt64/bin/python}"

for lib in "$ARDOUR_PREFIX"/lib/ardour[0-9]*; do ARDOUR_LIB=$(basename "$lib"); done

# Take the newest one: "waf install" does not remove the exe of an earlier build.
exe=$(ls "$ARDOUR_PREFIX"/lib/"$ARDOUR_LIB"/ardour-[0-9]*.exe | sort -V | tail -n 1)
version=$(basename "$exe" .exe)
version=${version#ardour-}
: "${ARDOUR_NAME:=Ardour-$version-w64-ucrt64-unofficial}"

# dep-pack must not pack the DLLs that are part of Windows itself.
system_dir=$(cygpath -m "$WINDIR")

rm -rf "$ARDOUR_OUT_DIR/$ARDOUR_NAME" "$ARDOUR_OUT_DIR/$ARDOUR_NAME.zip"
pkg="$ARDOUR_OUT_DIR/$ARDOUR_NAME"
mkdir -p "$pkg/bin" "$pkg/lib" "$pkg/share"

# Plugins and resources stay in lib/ardour9, programs and their DLLs go to bin/
cp -r "$ARDOUR_PREFIX/lib/$ARDOUR_LIB" "$pkg/lib/$ARDOUR_LIB"
cp -r "$ARDOUR_PREFIX/share/." "$pkg/share/"
cp "$ARDOUR_PREFIX"/bin/*.exe "$pkg/bin/"
mv "$pkg"/lib/"$ARDOUR_LIB"/*.dll "$pkg/lib/$ARDOUR_LIB"/*.exe "$pkg/bin/"
find "$pkg" \( -name "*.dll.a" -o -name "*.a" \) -delete

# The theme engine has to live under lib/gtk-2.0/engines, with this name
mkdir -p "$pkg/lib/gtk-2.0/engines"
mv "$pkg/lib/$ARDOUR_LIB/engines/clearlooks.dll" "$pkg/lib/gtk-2.0/engines/libclearlooks.la"
rmdir "$pkg/lib/$ARDOUR_LIB/engines"

# Data files of the LV2 core bundles
for bundle in "$MINGW_PREFIX"/lib/lv2/*.lv2; do
	mkdir -p "$pkg/lib/$ARDOUR_LIB/LV2/$(basename "$bundle")"
	cp "$bundle"/*.ttl "$pkg/lib/$ARDOUR_LIB/LV2/$(basename "$bundle")/"
done

# Copy every DLL from MSYS2 that the programs and plugins need next to the exe.
# dep-pack analyses one file per run.
while IFS= read -r -d '' file; do
	"$DEPPACK" -i "$system_dir" -s "$file" -d "$pkg/bin" > /dev/null
done < <(find "$pkg" -type f \( -name "*.exe" -o -name "*.dll" \) -print0)

# The crash reporter loads these two at run time. dep-pack cannot see that,
# and without them the crash reporter stays disabled.
cp "$MINGW_PREFIX"/bin/exchndl.dll "$MINGW_PREFIX"/bin/mgwhelp.dll "$pkg/bin/"

# The JACK backend loads libjack64.dll at run time. Without it the JACK
# backend is not available. dep-pack copies the DLLs libjack64.dll needs.
if [ -e "$pkg/lib/$ARDOUR_LIB/backends/jack_audiobackend.dll" ]; then
	"$DEPPACK" -i "$system_dir" -s "$MINGW_PREFIX/bin/libjack64.dll" -d "$pkg/bin" > /dev/null
fi

# Extra programs and content that the official Windows package bundles too.
# fetch-extras.sh downloads them beforehand.
if [ -n "${ARDOUR_EXTRAS_DIR:-}" ]; then
	extras="$ARDOUR_EXTRAS_DIR"

	mkdir -p "$pkg/video/harvid" "$pkg/video/xjadeo"
	tar --force-local -xJf "$extras"/harvid_*.tar.xz --strip-components=1 -C "$pkg/video/harvid"
	tar --force-local -xJf "$extras"/xjadeo_*.tar.xz --strip-components=1 -C "$pkg/video/xjadeo"
	# Ardour looks for the transcoder under these names on PATH.
	ln "$pkg/video/harvid/ffmpeg.exe" "$pkg/video/harvid/ffmpeg_harvid.exe" 2> /dev/null \
		|| cp "$pkg/video/harvid/ffmpeg.exe" "$pkg/video/harvid/ffmpeg_harvid.exe"
	ln "$pkg/video/harvid/ffprobe.exe" "$pkg/video/harvid/ffprobe_harvid.exe" 2> /dev/null \
		|| cp "$pkg/video/harvid/ffprobe.exe" "$pkg/video/harvid/ffprobe_harvid.exe"

	# Ardour finds the video tools through the registry, which a zip cannot
	# write. This launcher hands them over through the environment instead.
	printf '@echo off\r\nrem Start Ardour with the bundled video tools (harvid, xjadeo).\r\nsetlocal\r\nset "PATH=%%~dp0video\\harvid;%%PATH%%"\r\nset "XJREMOTE=%%~dp0video\\xjadeo\\xjadeo.exe"\r\nstart "" "%%~dp0bin\\%s" %%*\r\n' \
		"$(basename "$exe")" > "$pkg/start-with-video.bat"

	rm -f "$pkg/share/$ARDOUR_LIB"/media/*
	unzip -q -o -d "$pkg/share/$ARDOUR_LIB/media" "$extras/ArdourBundledMedia.zip"

	unzip -q -o -d "$pkg/lib/$ARDOUR_LIB/LV2" "$extras/harrison_lv2s-n.w64.zip"

	cp "$extras/versions.txt" "$pkg/bundled-extras.txt"
fi

"$PYTHON" - "$pkg" "$ARDOUR_OUT_DIR/$ARDOUR_NAME.zip" <<'EOF'
import os, sys, zipfile

root, out = sys.argv[1], sys.argv[2]
base = os.path.dirname(root)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for d, _, files in os.walk(root):
        for f in sorted(files):
            p = os.path.join(d, f)
            z.write(p, os.path.relpath(p, base))
EOF

echo "$ARDOUR_OUT_DIR/$ARDOUR_NAME.zip"
