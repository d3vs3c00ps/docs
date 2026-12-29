# shellcheck shell=bash
# For a course lesson: the page is the test. See lesson.py. A lesson's test file is:
#
#   # note: dev/nix/first-steps.md
#   # env: nixos
#   # nixos: ../../nixos/learn.nix
#   source "$NOTES_ROOT/tests/lib/lesson.sh"

# The container has Docker's random name; the reader's prompt and outputs have course-01.
hostname course-01
exec python3 "$NOTES_ROOT/tests/lib/lesson.py" "$NOTES_ROOT/content/$NIXOS_NOTE.md"
