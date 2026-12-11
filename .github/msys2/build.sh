#!/usr/bin/env bash
# Configure, build and install Ardour with the MSYS2 UCRT64 toolchain.
# Run inside an "MSYS2 UCRT64" shell.
#
# Environment:
#   ARDOUR_SRC    source tree (default: the repository containing this script)
#   ARDOUR_PREFIX install prefix, as a native Windows path with forward slashes
#   ARDOUR_JOBS   parallel build jobs (default: nproc)
#   PYTHON        Python used to run waf (default: /ucrt64/bin/python)
#
# No --freebie: that option is what puts the 10 minute time limit into the
# official demo build.
set -euo pipefail

: "${ARDOUR_SRC:=$(cd "$(dirname "$0")/../.." && pwd)}"
: "${ARDOUR_JOBS:=$(nproc)}"
: "${PYTHON:=/ucrt64/bin/python}"
: "${ARDOUR_PREFIX:?set ARDOUR_PREFIX to the install prefix, e.g. C:/out/inst}"

if [ "${MSYSTEM:-}" != "UCRT64" ]; then
	echo "Run this from an MSYS2 UCRT64 shell" >&2
	exit 1
fi

# PYTHON must be the native (mingw) Python: its sys.platform is "win32", which
# the waf scripts rely on to select the Windows specific build logic.
if [ "$("$PYTHON" -c 'import sys; print(sys.platform)')" != "win32" ]; then
	echo "$PYTHON is not a native Windows Python, use /ucrt64/bin/python" >&2
	exit 1
fi

cd "$ARDOUR_SRC"

# Source fixes for this toolchain that are not (yet) upstream. Each patch is
# skipped when it has been applied already.
for patch in "$(cd "$(dirname "$0")" && pwd)"/patches/*.patch; do
	[ -e "$patch" ] || continue
	if git apply --check "$patch" 2> /dev/null; then
		git apply "$patch"
	elif ! git apply --reverse --check "$patch" 2> /dev/null; then
		echo "cannot apply $patch" >&2
		exit 1
	fi
done

# --check-c-compiler/--check-cxx-compiler: waf picks MSVC when cl.exe is on PATH.
# --with-backends: no JACK backend. The JACK backend needs libjack64.dll (loaded
# at run time) and would otherwise be the default choice in the engine dialog,
# failing for anyone without a JACK server. See docs/windows-msys2-build.md.
"$PYTHON" ./waf configure \
	--check-c-compiler=gcc --check-cxx-compiler=g++ \
	--dist-target=mingw \
	--optimize \
	--cxx17 \
	--ptformat \
	--no-phone-home \
	--configdir=share \
	--with-backends=dummy,portaudio \
	--prefix="$ARDOUR_PREFIX"

"$PYTHON" ./waf -j"$ARDOUR_JOBS"
"$PYTHON" ./waf i18n
"$PYTHON" ./waf install
