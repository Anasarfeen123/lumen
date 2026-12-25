#!/usr/bin/env python3
"""sound-preset.py: a sound preset for one output (services/SoundPresets.qml).

  sound-preset.py list                  JSON: [{id, label, hint}]
  sound-preset.py run <preset> <node>   runs until stopped; <node> is the output's node.name
  sound-preset.py conf <preset> <node>  prints the PipeWire config it would use

An equaliser made of PipeWire's own filters, linked in front of that one output
("smart filter": WirePlumber puts it there and takes it away). The output stays the
default one, so volume, mute and other apps' routing are as before, and stopping
this gives the plain sound back. Each preset turns down first what it turns up
later, so loud music doesn't clip.
"""
import json
import os
import sys
import tempfile
from pathlib import Path

# label, hint, [type, Hz, dB, Q]
PRESETS = {
    "bass": ("More bass", "Deeper, for music", [("preamp", 0, -6, 1), ("lowshelf", 95, 6, 0.7), ("peaking", 280, -1.5, 1.0)]),
    "voice": ("Clear voices", "Lectures, calls, films", [("preamp", 0, -4, 1), ("lowshelf", 160, -4, 0.7), ("peaking", 2600, 4, 0.9)]),
    "warm": ("Warm", "Softer highs, easy for hours", [("preamp", 0, -2.5, 1), ("lowshelf", 220, 2.5, 0.7), ("highshelf", 5200, -3.5, 0.7)]),
    "speakers": ("Laptop speakers", "Fuller, without the rattle", [("preamp", 0, -5, 1), ("highpass", 85, 0, 0.7), ("peaking", 210, 4.5, 0.8), ("peaking", 3400, -2, 1.2), ("highshelf", 9000, 2.5, 0.7)]),
}


def conf(preset, node):
    if '"' in node or "\\" in node or not node:
        raise ValueError("Unusable output name")
    filters = []
    for kind, freq, gain, q in PRESETS[preset][2]:
        # a high shelf from 0 Hz is a plain volume change (how PipeWire does "Preamp" itself)
        kind, freq = ("highshelf", 0) if kind == "preamp" else (kind, freq)
        filters.append(f"{{ type = bq_{kind}, freq = {freq}, gain = {gain}, q = {q} }}")
    return f"""context.properties = {{ log.level = 1 }}
context.spa-libs = {{ audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }}
context.modules = [
    {{ name = libpipewire-module-rt args = {{ nice.level = -11 }} flags = [ ifexists nofail ] }}
    {{ name = libpipewire-module-protocol-native }}
    {{ name = libpipewire-module-client-node }}
    {{ name = libpipewire-module-adapter }}
    {{ name = libpipewire-module-filter-chain
      args = {{
        node.description = "Lumen sound preset"
        media.name = "Lumen sound preset"
        filter.graph = {{
          nodes = [ {{ type = builtin name = eq label = param_eq config = {{ filters = [ {" ".join(filters)} ] }} }} ]
          inputs = [ "eq:In 1" "eq:In 2" ]
          outputs = [ "eq:Out 1" "eq:Out 2" ]
        }}
        audio.channels = 2
        audio.position = [ FL FR ]
        capture.props = {{
          node.name = "lumen-preset-in"
          media.class = Audio/Sink
          priority.session = 0
          filter.smart = true
          filter.smart.name = "lumen-preset"
          filter.smart.target = {{ node.name = "{node}" }}
        }}
        playback.props = {{ node.name = "lumen-preset-out" node.passive = true }}
      }}
    }}
]
"""


def main(argv):
    if argv[:1] == ["list"]:
        print(json.dumps([dict(id=k, label=v[0], hint=v[1]) for k, v in PRESETS.items()]))
        return
    if len(argv) != 3 or argv[0] not in ("run", "conf") or argv[1] not in PRESETS:
        sys.exit(__doc__)
    text = conf(argv[1], argv[2])
    if argv[0] == "conf":
        print(text)
        return
    path = Path(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()) / "lumen-sound-preset.conf"      # PipeWire insists on ".conf"
    path.unlink(missing_ok=True)
    with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as f:
        f.write(text)
    os.execvp("pipewire", ["pipewire", "-c", str(path)])


if __name__ == "__main__":
    main(sys.argv[1:])
