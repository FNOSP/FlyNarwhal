# Vendored override of media_kit_libs_macos_video for FlyNarwhal.
#
# Default path: fetch the pinned universal (arm64 + x86_64) libmpv gpu-next
# bundle declared in scripts/libmpv/libmpv.lock.json and verify its SHA-256
# (plus per-binary manifest checksums) via scripts/libmpv/fetch_libmpv.dart.
# The lock tag and archive SHA-256 are the single source of truth; do not add
# fallback downloads to upstream media-kit v0.7.x bundles here (mpv 0.36 lacks
# MPV_RENDER_PARAM_RENDERER required by native composition).
#
# Local development override (explicit opt-in only):
#   make MPV_GPU_NEXT_DIR=/path/to/bundle-containing-Mpv.xcframework

REPO_ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/../../..)
MPV_GPU_NEXT_DIR ?=

.PHONY: all clean

ifeq ($(strip $(MPV_GPU_NEXT_DIR)),)
.PHONY: pinned-libmpv
all: pinned-libmpv

pinned-libmpv:
	dart run "$(REPO_ROOT)/scripts/libmpv/fetch_libmpv.dart" macos
else
.PHONY: local-libmpv
all: local-libmpv

local-libmpv:
	@test -d "$(MPV_GPU_NEXT_DIR)/Mpv.xcframework" || { echo "error: $(MPV_GPU_NEXT_DIR) has no Mpv.xcframework"; exit 1; }
	rm -rf Frameworks
	mkdir -p Frameworks/.symlinks/mpv
	cp -R "$(MPV_GPU_NEXT_DIR)"/*.xcframework Frameworks/
	@if [ -f "$(MPV_GPU_NEXT_DIR)/manifest.json" ]; then cp "$(MPV_GPU_NEXT_DIR)/manifest.json" Frameworks/manifest.json; fi
	sed -i '' 's/\r$$//g' create_framework_symlinks.sh
	sh create_framework_symlinks.sh Frameworks/Mpv.xcframework Frameworks/.symlinks/mpv
endif

clean:
	rm -rf .cache Frameworks
	rm -f ./Headers/mpv/*.h
