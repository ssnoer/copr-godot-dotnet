#!/usr/bin/env bash
#
# packager.sh — Bump version, build SRPM, submit to COPR
#
# Usage:
#   ./packager.sh build                          # build current version + submit
#   ./packager.sh build --build-only             # build SRPM only, don't submit
#   ./packager.sh build --copr-project user/repo
#   ./packager.sh bump 4.7.0 stable 2026-06-15  # bump then build + submit
#   ./packager.sh bump 4.7.0 stable 2026-06-15 --build-only
#
set -euo pipefail

# ─── Configuration ────────────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SPEC_NAME="godot-dotnet.spec"
SPEC_PATH="$SCRIPT_DIR/$SPEC_NAME"
METAINFO_PATH="$SCRIPT_DIR/godot-dotnet.metainfo.xml"
COPR_PROJECT="${COPR_PROJECT:-ssnoer/godot-dotnet}"
BUILD_ONLY=false
MAINTAINER="${MAINTAINER:-Sebastian August Snoer <ssnoer@proton.me>}"

# Files we place into ~/rpmbuild — tracked for cleanup
CREATED_FILES=()

# ─── Helpers ──────────────────────────────────────────────────────────────────
usage() {
    cat <<EOF
Usage: $0 <command> [options]

Commands:
  build                             Build SRPM from current spec and submit to COPR
  bump <version> <status> <date>    Update spec + metainfo, then build and submit

Options (apply to both commands):
  --build-only                      Build the SRPM but don't submit to COPR
  --copr-project NAME               COPR project name (default: \$COPR_PROJECT or godot-dotnet)
  -h, --help                        Show this help

Environment variables:
  COPR_PROJECT    COPR project (e.g. myuser/godot-dotnet)
  MAINTAINER      Changelog author (e.g. "Jane Doe <jane@example.com>")

Examples:
  $0 build
  $0 build --build-only
  $0 bump 4.7.0 stable 2026-06-15
  $0 bump 4.7.0 stable 2026-06-15 --build-only --copr-project myuser/godot-dotnet
EOF
    exit 0
}

check_cmd() {
    if ! command -v "$1" &>/dev/null; then
        echo "ERROR: '$1' not found. Install it with: sudo dnf install $2" >&2
        exit 1
    fi
}

track_file() {
    CREATED_FILES+=("$1")
}

cleanup() {
    echo "==> Cleaning up files we created in ~/rpmbuild..."
    for f in "${CREATED_FILES[@]}"; do
        if [[ -e "$f" ]]; then
            rm -f "$f"
            echo "    removed $f"
        fi
    done
}

# ─── Parse command ────────────────────────────────────────────────────────────
if [[ $# -eq 0 ]]; then
    usage
fi

COMMAND="$1"
shift

case "$COMMAND" in
    build) ;;
    bump)
        BUMP_VERSION="${1:?bump requires: <version> <status> <date>}"
        BUMP_STATUS="${2:?bump requires: <version> <status> <date>}"
        BUMP_DATE="${3:?bump requires: <version> <status> <date>}"
        shift 3
        ;;
    -h|--help)
        usage
        ;;
    *)
        echo "Unknown command: $COMMAND (expected 'build' or 'bump')" >&2
        exit 1
        ;;
esac

# ─── Parse remaining flags ───────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
    case "$1" in
        --build-only)
            BUILD_ONLY=true
            shift
            ;;
        --copr-project)
            COPR_PROJECT="$2"
            shift 2
            ;;
        --copr-project=*)
            COPR_PROJECT="${1#*=}"
            shift
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

# ─── Preflight checks ────────────────────────────────────────────────────────
check_cmd rpmdev-setuptree rpmdevtools
check_cmd rpmbuild rpm-build
check_cmd spectool rpmdevtools
if [[ "$BUILD_ONLY" == false ]]; then
    check_cmd copr-cli copr-cli
fi

for src_file in "$SPEC_NAME" godot-dotnet.desktop godot-dotnet.metainfo.xml; do
    if [[ ! -f "$SCRIPT_DIR/$src_file" ]]; then
        echo "ERROR: Missing $src_file in $SCRIPT_DIR" >&2
        exit 1
    fi
done

# ─── Bump version (if requested) ─────────────────────────────────────────────
if [[ "$COMMAND" == "bump" ]]; then
    echo "==> Bumping version to ${BUMP_VERSION}-${BUMP_STATUS} (${BUMP_DATE})"

    # Update spec globals
    sed -i "s/^%global godot_version .*/%global godot_version ${BUMP_VERSION}/" "$SPEC_PATH"
    sed -i "s/^%global godot_status .*/%global godot_status ${BUMP_STATUS}/" "$SPEC_PATH"

    # Reset Release to 1
    sed -i "s/^Release:        [0-9]\+/Release:        1/" "$SPEC_PATH"

    # Prepend changelog entry
    CHANGELOG_DATE="$(date -d "$BUMP_DATE" +"%a %b %d %Y")"
    CHANGELOG_ENTRY="* ${CHANGELOG_DATE} ${MAINTAINER} - ${BUMP_VERSION}-1\n- Update to Godot Engine .NET build ${BUMP_VERSION}-${BUMP_STATUS}"
    sed -i "/^%changelog$/a\\${CHANGELOG_ENTRY}" "$SPEC_PATH"

    # Add release to metainfo
    sed -i "/<releases>/a\\    <release version=\"${BUMP_VERSION}\" date=\"${BUMP_DATE}\" />" "$METAINFO_PATH"

    echo "    Spec and metainfo updated."
fi

# ─── Extract version from spec ────────────────────────────────────────────────
GODOT_VERSION="$(rpmspec -q --qf '%{version}-%{release}\n' "$SPEC_PATH" 2>/dev/null | head -1)"
echo "==> Building godot-dotnet ${GODOT_VERSION}"

# ─── Set up rpmbuild tree ────────────────────────────────────────────────────
rpmdev-setuptree

# Clean up only our files on exit — success or failure
trap cleanup EXIT

# ─── Copy sources into place ─────────────────────────────────────────────────
cp "$SPEC_PATH" ~/rpmbuild/SPECS/
track_file ~/rpmbuild/SPECS/"$SPEC_NAME"

cp "$SCRIPT_DIR/godot-dotnet.desktop" ~/rpmbuild/SOURCES/
track_file ~/rpmbuild/SOURCES/godot-dotnet.desktop

cp "$SCRIPT_DIR/godot-dotnet.metainfo.xml" ~/rpmbuild/SOURCES/
track_file ~/rpmbuild/SOURCES/godot-dotnet.metainfo.xml

# ─── Download upstream zip ────────────────────────────────────────────────────
echo "==> Downloading upstream source..."
spectool -g -R ~/rpmbuild/SPECS/"$SPEC_NAME"

# Track whatever spectool downloaded
for f in ~/rpmbuild/SOURCES/Godot_v*; do
    [[ -e "$f" ]] && track_file "$f"
done

# ─── Build SRPM ──────────────────────────────────────────────────────────────
echo "==> Building SRPM..."
rpmbuild -bs ~/rpmbuild/SPECS/"$SPEC_NAME"

# ─── Locate and rescue the SRPM before cleanup ───────────────────────────────
SRPM="$(find ~/rpmbuild/SRPMS/ -name "godot-dotnet-*.src.rpm" -printf '%T@ %p\n' \
        | sort -rn | head -1 | cut -d' ' -f2-)"

if [[ -z "$SRPM" ]]; then
    echo "ERROR: No SRPM found in ~/rpmbuild/SRPMS/" >&2
    exit 1
fi

# Track the SRPM in rpmbuild for cleanup, but copy it out first
SRPM_OUT="$SCRIPT_DIR/$(basename "$SRPM")"
cp "$SRPM" "$SRPM_OUT"
track_file "$SRPM"
echo "==> SRPM saved: $SRPM_OUT"

# ─── Submit to COPR ──────────────────────────────────────────────────────────
if [[ "$BUILD_ONLY" == true ]]; then
    echo "==> --build-only specified, skipping COPR submission."
    echo "    To submit manually:"
    echo "    copr-cli build $COPR_PROJECT $SRPM_OUT"
    exit 0
fi

echo "==> Submitting to COPR project: $COPR_PROJECT"
copr-cli build "$COPR_PROJECT" "$SRPM_OUT"

echo "==> Done! Check build status at:"
echo "    https://copr.fedorainfracloud.org/coprs/${COPR_PROJECT/\//\/}/builds/"
