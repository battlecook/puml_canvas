#!/bin/sh
# Makes the pictures of README.md: make.sh /path/to/plantuml.jar
# Run it in the root of the repository. Needs Java, Flutter and Pillow.
set -e
work=$(mktemp -d)
mkdir "$work/ours" "$work/official" "$work/double"
SHOWCASE_OUT="$work/ours" flutter test tool/showcase/render.dart
for f in tool/showcase/*.puml; do
  # PlantUML gets the same sources, at twice the size like ours.
  awk 'NR == 1 { print; print "scale 2"; next } 1' "$f" \
    > "$work/double/$(basename "$f")"
done
java -Djava.awt.headless=true -jar "$1" -tpng -o "$work/official" \
  "$work/double"/*.puml
mkdir -p doc/images
python3 tool/showcase/compose.py "$work/ours" "$work/official" doc/images
