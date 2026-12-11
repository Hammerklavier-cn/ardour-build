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
#
# Layout (same as the official Windows package):
#   bin/                 Ardour exe, its DLLs and helper programs
#   lib/ardour9/         backends, panners, control surfaces, LV2 plugins
#   lib/gtk-2.0/engines/ the clearlooks theme engine
#   share/               ardour9 resources and translations
set -euo pipefail

: "${ARDOUR_PREFIX:?set ARDOUR_PREFIX to the install prefix, e.g. C:/out/inst}"
: "${ARDOUR_OUT_DIR:?set ARDOUR_OUT_DIR to the output directory, e.g. C:/out}"
: "${DEPPACK:=dep-pack}"
: "${PYTHON:=/ucrt64/bin/python}"

for lib in "$ARDOUR_PREFIX"/lib/ardour[0-9]*; do ARDOUR_LIB=$(basename "$lib"); done

exe=$(ls "$ARDOUR_PREFIX"/lib/"$ARDOUR_LIB"/ardour-[0-9]*.exe | head -n1)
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
