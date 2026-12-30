#!/bin/sh
# Runs the training engine's tests. Works with or without Xcode installed.
cd "$(dirname "$0")/HeadroomKit" || exit 1
if xcodebuild -version >/dev/null 2>&1; then exec swift test -Xswiftc -O "$@"; fi
F=/Library/Developer/CommandLineTools/Library/Developer
exec swift test -Xswiftc -O -Xswiftc -F -Xswiftc $F/Frameworks -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays \
  -Xlinker -F -Xlinker $F/Frameworks -Xlinker -rpath -Xlinker $F/Frameworks -Xlinker -rpath -Xlinker $F/usr/lib "$@"
