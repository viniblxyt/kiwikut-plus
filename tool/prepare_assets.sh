#!/usr/bin/env bash
# Baixa as fontes e gera os ícones do KiwiKut+.
# Rode uma vez depois de clonar, antes de "flutter run". O GitHub Actions roda sozinho.
set -euo pipefail
cd "$(dirname "$0")/.."
BASE=https://raw.githubusercontent.com/google/fonts/main
mkdir -p assets/fonts
FONTS=(
  "Nunito-VF.ttf ofl/nunito/Nunito%5Bwght%5D.ttf bb55a5ca5c2042335b3991af27c4d0705d0ef41cac6164ac737fd8f2a1e85207"
  "Caveat-VF.ttf ofl/caveat/Caveat%5Bwght%5D.ttf 0bdb6b660482d31531b3945849fba5916b3ef8695da7024a9e6b9ee3c4157988"
  "Oswald-VF.ttf ofl/oswald/Oswald%5Bwght%5D.ttf 5b38c246e255a12f5712d640d56bcced0472466fc68983d2d0410ec0457c2817"
  "PlayfairDisplay-VF.ttf ofl/playfairdisplay/PlayfairDisplay%5Bwght%5D.ttf c40f2293766a503bc70cce9e512ef844a4ccb7cbcde792fe2ea31d191917d8d6"
  "Anton-Regular.ttf ofl/anton/Anton-Regular.ttf a4ba3a92350ebb031da0cb47630ac49eb265082ca1bc0450442f4a83ab947cab"
  "Bangers-Regular.ttf ofl/bangers/Bangers-Regular.ttf 4160a7311de9342674cce9160cde9fcbb30f48190397d86ff1b70b455af65824"
  "BebasNeue-Regular.ttf ofl/bebasneue/BebasNeue-Regular.ttf 08e4623805102d819f58601e46e345648846075e363b2ceb23313c2d1c83ec73"
  "Lobster-Regular.ttf ofl/lobster/Lobster-Regular.ttf d6568e697fd50cedc0be04d8aae4127fe95add607e7bff954ca88604be80c205"
  "Pacifico-Regular.ttf ofl/pacifico/Pacifico-Regular.ttf 5b6c0d5334a7bf77dea52b975c5a0c408878c0f7115ed5b6fb151f634b7bf701"
  "PermanentMarker-Regular.ttf apache/permanentmarker/PermanentMarker-Regular.ttf 28f82c8a7943cb8e9d599f8554da1d4fc75dbcf69b9885ad6c0611d20c6946c5"
)
for spec in "${FONTS[@]}"; do
  read -r name path sum <<<"$spec"
  if [ ! -f "assets/fonts/$name" ]; then
    curl -fsSL --retry 3 -o "assets/fonts/$name" "$BASE/$path"
  fi
  got=$( (sha256sum "assets/fonts/$name" 2>/dev/null || shasum -a 256 "assets/fonts/$name") | cut -d' ' -f1)
  if [ "$got" != "$sum" ]; then
    echo "A fonte $name não confere ($got)" >&2
    exit 1
  fi
done
python3 -c "import PIL" 2>/dev/null || python3 -m pip install --quiet --user pillow 2>/dev/null || python3 -m pip install --quiet --break-system-packages pillow
python3 tool/make_icon.py .
echo "Fontes e ícones prontos."
