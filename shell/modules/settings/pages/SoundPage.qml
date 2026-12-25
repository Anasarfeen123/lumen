// Sound: output + input devices, volume, microphone.
import QtQuick
import Quickshell.Services.Pipewire
import qs.theme
import qs.components
import qs.services
import ".."

Page {

    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio)

    Group {
        title: "Output"
        SetRow {
            icon: Audio.muted ? "volume_off" : "volume_up"
            title: "Volume"
            description: Audio.muted ? "Muted" : Math.round(Audio.volume * 100) + "%"
            Row {
                spacing: Theme.space.s2
                LSlider { width: 240; icon: "volume_up"; value: Audio.volume; dimmed: Audio.muted; onMoved: v => Audio.nudge(v - Audio.volume) }
                IconButton { icon: Audio.muted ? "volume_off" : "volume_mute"; onActivated: Audio.toggleMute() }
            }
        }
        Repeater {
            model: Audio.sinks
            delegate: SetRow {
                required property var modelData
                icon: /headphone|headset/i.test(Audio.label(modelData)) ? "headphones" : /hdmi|displayport/i.test(Audio.label(modelData)) ? "tv" : "speaker"
                title: Audio.label(modelData)
                LIcon {
                    icon: Audio.sink === modelData ? "radio_button_checked" : "radio_button_unchecked"
                    fill: Audio.sink === modelData ? 1 : 0
                    color: Audio.sink === modelData ? Theme.accent : Theme.textMuted
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: Audio.setSink(modelData) }
                }
            }
        }
    }

    Group {
        title: "Sound preset"
        SetRow {
            icon: "graphic_eq"
            title: Audio.deviceName || "This output"
            description: "Each output keeps its own"
            LDropdown { options: SoundPresets.options; current: SoundPresets.current; onPicked: id => SoundPresets.set(id) }
        }
    }

    Group {
        title: "Input"
        SetRow {
            icon: Audio.micMuted ? "mic_off" : "mic"
            title: "Microphone"
            description: Audio.micMuted ? "Muted — Super+Alt+M" : "On — Super+Alt+M to mute"
            LSwitch { checked: !Audio.micMuted; onToggled: Audio.toggleMicMute() }
        }
        Repeater {
            model: sources
            delegate: SetRow {
                required property var modelData
                icon: "mic_external_on"
                title: Audio.label(modelData)
                LIcon {
                    icon: Audio.source === modelData ? "radio_button_checked" : "radio_button_unchecked"
                    fill: Audio.source === modelData ? 1 : 0
                    color: Audio.source === modelData ? Theme.accent : Theme.textMuted
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: Pipewire.preferredDefaultAudioSource = modelData }
                }
            }
        }
    }

    Group {
        title: "Music"
        SetRow {
            icon: "queue_music"
            title: "Music app"
            description: "ytm-rs, or YouTube Music in your browser. Super+Shift+M opens it."
            Segmented {
                width: 340
                options: [{ id: "auto", label: "Auto" }, { id: "ytmrs", label: "ytm-rs" }, { id: "ytmusic", label: "Web" }, { id: "spotify", label: "Spotify" }]
                current: Persist.data.musicApp ?? "auto"
                onPicked: id => Persist.data.musicApp = id
            }
        }
        SetRow {
            icon: "palette"
            title: "Match Lumen's colours in ytm-rs"
            description: MusicApp.ownFile ? "In ytm-rs: Settings › Appearance › Accent colour › From file" : "You have your own theme.conf, so Lumen leaves it alone"
            LSwitch { checked: Persist.data.ytmTheme ?? true; onToggled: Persist.data.ytmTheme = !checked }
        }
        SetRow {
            icon: "picture_in_picture_alt"
            title: "Mini player when you hide the music app"
            description: "A small player when you hide the music window. Also Ctrl+Super+P."
            LSwitch { checked: Persist.data.musicPip ?? true; onToggled: Persist.data.musicPip = !checked }
        }
        SetRow {
            icon: "headphones"
            title: "Music while studying"
            description: "Study plays your paused music, and pauses it at the end"
            LSwitch { checked: Persist.data.studyMusic ?? true; onToggled: Persist.data.studyMusic = !checked }
        }
        SetRow {
            icon: "lyrics"
            title: "Lyrics"
            description: "From lrclib.net. Sends only the song's title and artist, while lyrics are on screen."
            LSwitch { checked: Persist.data.lyrics ?? true; onToggled: Persist.data.lyrics = !checked }
        }
    }
}
