#!/bin/bash
# Run in a new checkout. All inputs are public and verified before loading.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .cache Models/{vsr,lm}
if [[ ! -x .venv/bin/python ]]; then
  uv venv --python 3.14.6 --managed-python .venv
fi
uv pip install --python .venv/bin/python -r Engine/requirements.txt
fetch() {
  local url=$1 file=$2 sum=$3
  if [[ -s "$file" ]] && [[ "$(shasum -a 256 "$file" | cut -d ' ' -f 1)" == "$sum" ]]; then return; fi
  echo "Downloading $file"
  curl -fLsS --retry 3 "$url" -o "$file.part"
  echo "$sum  $file.part" | shasum -a 256 -c -
  mv "$file.part" "$file"
}
vsr=https://huggingface.co/Amanvir/LRS3_V_WER19.1/resolve/c0b413f56b164565865a63f00774ee55a9738cc5
lm=https://huggingface.co/Amanvir/lm_en_subword/resolve/f4e39b6d0904b2a900c53a2fff0377796c797bdc
fetch "$vsr/model.json" Models/vsr/model.json e062e8c58579f54cb51087e639e674781189809905db4162efe0fe1325356d4f
fetch "$vsr/model.pth" Models/vsr/model.pth e740cef369abeabd0ba2c18e37a0661342e1d94d432d6caa77755a11821d8fe3
fetch "$lm/model.json" Models/lm/model.json 6e2d2004e4066af3e5a3d74c53b0d648fd53904da07178671d1cbe28a206d548
fetch "$lm/model.pth" Models/lm/model.pth c75aa39020dec98f432c8689b145d3f4cc407d4daa90a0c64202386c34f83c18
fetch https://raw.githubusercontent.com/md-vsr/lip-reading-ai/e42d491e89b624354213e5c3882b7ce833a8895e/samples/test.mp4 Models/example.mp4 05db7054b4153b776693d1974fa614f4fce5975508d4a96935f934af2da34c45
sample() {
  local url=https://raw.githubusercontent.com/filby89/spectre/master/samples/LRS3/$1.mp4
  fetch "$url" ".cache/$1.mp4" "$3"
  ffmpeg -loglevel error -y -i ".cache/$1.mp4" -map 0:v:0 -an -c:v libx264 -crf 15 -pix_fmt yuv420p "Models/$2.mp4"
}
sample PbgB2TaYhio_00007 short d09b57c7c643443d8d9f15bd08822b8ebf115a0f3026fdaf0225526c4370ce9c
sample 0Fi83BHQsMA_00002 walk 0b284d594d4a58c449bd6ba27233cb9e2ee12c5a30598cd0ca817204da259158
sample OzA6jRYjVQs_00004 outcome 473e55c8d74fd8a3b6b752b19bac049a2d14730eef82681049d9567301a37a30
sample QoT0S2vu9m4_00002 hour d215afa92181703cbe14103c82876974a87f98ca1b5f4bedeffab7ab719efaeb
Scripts/build.sh
