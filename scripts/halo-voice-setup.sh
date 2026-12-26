#!/bin/sh
# halo-voice-setup.sh — a natural voice for Halo: Kokoro, with Piper to fall back on (both offline).
#
# Started from Settings → Halo → Voice, in a terminal you can read. It shows
# every command and asks before running anything. What it does:
#   1. makes a Python environment just for Piper:   ~/.local/share/lumen/piper
#      (no sudo, nothing system-wide; delete that folder to remove it all)
#   2. installs Piper into it from PyPI:            pip install piper-tts
#      (https://pypi.org/project/piper-tts — the Open Home Foundation's Piper)
#   3. downloads the Kokoro voice model (Apache-2.0) and four voices from
#      https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX (checksums below)
#      into ~/.local/share/lumen/kokoro
#   4. downloads a voice from Piper's own voice repository on Hugging Face
#      (https://huggingface.co/rhasspy/piper-voices) into
#      ~/.local/share/lumen/voices
# Speech then runs entirely on this computer.
#
#   halo-voice-setup.sh            the whole thing
#   halo-voice-setup.sh kokoro     just Kokoro (needs Piper's environment)
#   halo-voice-setup.sh ears       better listening: Parakeet v2 by NVIDIA (CC-BY-4.0, English), 660 MB from
#                                  https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8
#                                  into ~/.local/share/lumen/parakeet, and sherpa-onnx from PyPI to run it
#   halo-voice-setup.sh voice <name>   just one more voice (e.g. en_GB-alan-medium)
set -eu

DATA=${XDG_DATA_HOME:-$HOME/.local/share}/lumen
VENV=$DATA/piper
VOICES=$DATA/voices
KOKORO=$DATA/kokoro
HF=https://huggingface.co/rhasspy/piper-voices/resolve/main

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
dim() { printf '\033[2m%s\033[0m\n' "$*"; }
run() { printf '\033[36m$ %s\033[0m\n' "$*"; "$@"; }
ask() { printf '%s [y/N] ' "$1"; read -r a; [ "$a" = y ] || [ "$a" = Y ]; }

# en_US-lessac-medium → en/en_US/lessac/medium/en_US-lessac-medium
voice_path() {
    name=$1
    lang=${name%%-*}                   # en_US
    rest=${name#*-}                    # lessac-medium
    speaker=${rest%-*}                 # lessac
    quality=${rest##*-}                # medium
    printf '%s/%s/%s/%s/%s' "${lang%%_*}" "$lang" "$speaker" "$quality" "$name"
}
get_voice() {
    p=$(voice_path "$1")
    mkdir -p "$VOICES"
    run curl -fL --progress-bar -o "$VOICES/$1.onnx" "$HF/$p.onnx"
    run curl -fL --progress-bar -o "$VOICES/$1.onnx.json" "$HF/$p.onnx.json"
}

# Kokoro-82M (Apache-2.0), one fixed revision, checked after downloading
KREV=1939ad2a8e416c0acfeecc08a694d14ef25f2231
get_kokoro() {
    mkdir -p "$KOKORO/voices"
    base=https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/$KREV
    while read -r sum from to; do
        [ -n "$sum" ] || continue
        if printf '%s  %s\n' "$sum" "$KOKORO/$to" | sha256sum -c --status 2>/dev/null; then continue; fi
        run curl -fL --progress-bar -o "$KOKORO/$to.part" "$base/$from" || return 1
        printf '%s  %s\n' "$sum" "$KOKORO/$to.part" | sha256sum -c --status || { rm -f "$KOKORO/$to.part"; echo "$to didn't arrive intact; run this again."; return 1; }
        mv "$KOKORO/$to.part" "$KOKORO/$to"
    done <<EOF
77a02c8e164413299b4b4c403b14f8e0e1c1b727db4d46a09d6327b861060a34 tokenizer.json tokenizer.json
d583ccff3cdca2f7fae535cb998ac07e9fcb90f09737b9a41fa2734ec44a8f0b voices/af_heart.bin voices/af_heart.bin
1d1f21dd8da39c30705cd4c75d039d265e9bc4a2a93ed09bc9e1b1225eb95ba1 voices/am_michael.bin voices/am_michael.bin
669fe0647f9dd04fcab92f1439a40eeb4c8b4ab1f82e4996fe3d918ce4a63b73 voices/bf_emma.bin voices/bf_emma.bin
c4b235a4c1f2cd3b939fed08b899ce9385638b763f7b73a59616c4fc9bd6c9bc voices/bm_george.bin voices/bm_george.bin
fbae9257e1e05ffc727e951ef9b9c98418e6d79f1c9b6b13bd59f5c9028a1478 onnx/model_quantized.onnx model.onnx
EOF
}

# Parakeet TDT 0.6B v2, one fixed revision, checked after downloading
PREV=c71fb9dd741f3f98f5149db796c59affd29341f3
get_ears() {
    ears=$DATA/parakeet
    mkdir -p "$ears"
    [ -x "$VENV/bin/python" ] || run python3 -m venv "$VENV"
    run "$VENV/bin/python" -m pip install --quiet "sherpa-onnx==2.0.4" numpy || return 1
    base=https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/$PREV
    while read -r sum f; do
        [ -n "$sum" ] || continue
        if printf '%s  %s\n' "$sum" "$ears/$f" | sha256sum -c --status 2>/dev/null; then continue; fi
        run curl -fL --progress-bar -o "$ears/$f.part" "$base/$f" || return 1
        printf '%s  %s\n' "$sum" "$ears/$f.part" | sha256sum -c --status || { rm -f "$ears/$f.part"; echo "$f didn't arrive intact; run this again."; return 1; }
        mv "$ears/$f.part" "$ears/$f"
    done <<EOF
928beda4b0aeebed5f577a60d7047a798228073fc3d32782ed3e7526f5760353 encoder.int8.onnx
4d097bae3bac5c96018d5293ba39f1b657296102b142affda40378f38b020f41 decoder.int8.onnx
77a29f3e5ac7d37074e0af465391b80f314015d5b97f0f90c6c7767f1d56f428 joiner.int8.onnx
ec182b70dd42113aff6c5372c75cac58c952443eb22322f57bbd7f53977d497d tokens.txt
EOF
}

if [ "${1:-}" = ears ]; then
    bold "Better listening for Halo"
    echo "Downloads Parakeet (660 MB) into $DATA/parakeet. It runs on the processor, only on this computer,"
    echo "and uses about 1.3 GB of memory while you talk."
    dim "To undo: rm -rf \"$DATA/parakeet\""
    ask "Go ahead?" || { echo "Nothing changed."; exit 0; }
    get_ears && bold "Done. Halo listens with Parakeet from the next time you talk."
    exit
fi
if [ "${1:-}" = kokoro ]; then
    get_kokoro; exit
fi
if [ "${1:-}" = voice ] && [ -n "${2:-}" ]; then
    get_voice "$2"; exit 0
fi

bold "A natural voice for Halo"
echo
echo "This will:"
echo "  1. make a Python environment just for Piper in $VENV"
echo "  2. install the piper-tts package into it from PyPI (about 40 MB)"
echo "  3. download the Kokoro voice model with four voices (about 95 MB) into $KOKORO"
echo "  4. download one Piper voice (about 60 MB) into $VOICES, to fall back on"
echo
dim "Nothing needs sudo. To undo: rm -rf \"$VENV\" \"$VOICES\" \"$KOKORO\""
echo
ask "Go ahead?" || { echo "Nothing changed."; exit 0; }
echo

command -v python3 >/dev/null || { echo "python3 is missing (sudo dnf install python3)"; exit 1; }
[ -x "$VENV/bin/python" ] || run python3 -m venv "$VENV"
run "$VENV/bin/python" -m pip install --upgrade --quiet pip
run "$VENV/bin/python" -m pip install --quiet piper-tts
echo
get_kokoro
get_voice en_US-lessac-medium
echo
bold "Done — Halo has its new voice."
dim "Try it: Settings → Halo → Voice → Test. Close this window when you like."
