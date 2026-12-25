// Halo (Super+Shift+Space): on or off, its name and manner, voice, and what it
// may bring up by itself. Models: AiModelsPage. Calendars and mail: AccountsPage.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.components
import qs.services
import ".."

Page {
    id: page
    Component.onCompleted: Ai.refreshStatus()

    readonly property var info: Ai.providerInfo(Ai.provider) ?? ({})
    // remembered so the Halo switch can put back whatever you had before
    property string lastProvider: "ollama"
    // whisper-cli and whisper-server from whisper.cpp's own source (the same
    // version Fedora packages), on the GPU through Vulkan
    readonly property string whisperBuild:
        "sudo dnf install git cmake gcc-c++ glslc vulkan-headers vulkan-loader-devel\n"
        + "[ -d /tmp/whisper.cpp ] || git clone --depth 1 --branch v1.8.1 https://github.com/ggml-org/whisper.cpp /tmp/whisper.cpp\n"
        + "cmake -S /tmp/whisper.cpp -B /tmp/whisper.cpp/build-vk -DGGML_VULKAN=ON -DBUILD_SHARED_LIBS=OFF -DCMAKE_BUILD_TYPE=Release\n"
        + "cmake --build /tmp/whisper.cpp/build-vk -j --target whisper-cli whisper-server\n"
        + "install -Dm755 /tmp/whisper.cpp/build-vk/bin/whisper-cli ~/.local/bin/whisper-cli\n"
        + "install -Dm755 /tmp/whisper.cpp/build-vk/bin/whisper-server ~/.local/bin/whisper-server\n"
    readonly property string whisperSetup:
        whisperBuild
        + "mkdir -p ~/.local/share/lumen/whisper\n"
        + "[ -s ~/.local/share/lumen/whisper/ggml-base.en.bin ] || curl -L -o ~/.local/share/lumen/whisper/ggml-base.en.bin https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin\n"

    function choose(id) {
        lastProvider = id;
        Persist.data.aiProvider = id;
        // "auto" is Ollama's own word for "pick the best installed model"
        Persist.data.aiModel = id === "ollama" ? "auto" : "";
        Ai.refreshStatus();
    }

    Group {
        SetRow {
            icon: "auto_awesome"
            title: Ai.provider === "off" ? "Answers" : "Answers from " + page.info.label.replace(/^This /, "this ")
            description: Ai.provider === "off" ? "Off: no model is ever contacted"
                : !Ai.configured ? "Not set up yet: see Models"
                : Ai.local ? "Answers never leave this computer" : "Your key is stored on this computer only"
            LSwitch {
                checked: Ai.provider !== "off"
                // (the switch reports a click; checked is still the old state)
                onToggled: {
                    if (checked) { page.lastProvider = Ai.provider; Persist.data.aiProvider = "off"; Ai.refreshStatus(); }
                    else page.choose(page.lastProvider);
                }
            }
        }
        SetRow {
            icon: "badge"
            title: "Names"
            description: "What it's called, and what it calls you"
            Row {
                spacing: 8
                LField { width: 120; icon: "auto_awesome"; placeholder: "Halo"; text: Persist.data.haloName ?? ""; clearOnAccept: false
                         onAccepted: t => Persist.data.haloName = t.trim().slice(0, 24) }
                LField { width: 130; icon: "person"; placeholder: Halo.firstName || "Your name"; text: Persist.data.haloCall ?? ""; clearOnAccept: false
                         onAccepted: t => Persist.data.haloCall = t.trim().slice(0, 32) }
            }
        }
        SetRow {
            icon: "theater_comedy"
            title: "Character"
            Segmented {
                width: 260
                options: [{ id: "calm", label: "Calm" }, { id: "friendly", label: "Friendly" }, { id: "jarvis", label: "Jarvis" }]
                current: Halo.character
                onPicked: id => Persist.data.haloCharacter = id
            }
        }
        SetRow {
            icon: "campaign"
            title: "Speaks up"
            description: ({ silent: "Only when it's urgent, or when you ask",
                            helpful: "When something deserves it",
                            companion: "Also small things, like a goodnight" })[Halo.chattiness] ?? ""
            Segmented {
                width: 300
                options: [{ id: "silent", label: "Silent" }, { id: "helpful", label: "Helpful" }, { id: "companion", label: "Companion" }]
                current: Halo.chattiness
                onPicked: id => Persist.data.haloChattiness = id
            }
        }
    }

    Group {
        title: "Voice"
        SetRow {
            icon: Voice.canListen ? "mic" : "mic_off"
            title: Voice.canListen ? "Talk to " + Halo.name : "Voice isn't set up"
            description: Voice.canListen ? "Super+Alt+H, then just speak. Heard on this computer; nothing is kept."
                : "Needs whisper.cpp, built on this computer. Copy the commands into a terminal, then Check again."
            Row {
                spacing: 8
                Button { visible: !Voice.canListen || !Voice.canStream; text: "Copy commands"; icon: "content_copy"
                         onActivated: Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", Voice.canListen ? page.whisperBuild : page.whisperSetup]) }
                Button { visible: !Voice.canListen || !Voice.canStream; text: "Check again"; onActivated: Voice.refresh() }
            }
        }
        SetRow {
            icon: "record_voice_over"
            title: "Speak replies"
            Segmented {
                width: 260
                options: [{ id: "off", label: "Off" }, { id: "on", label: "On" }, { id: "headphones", label: "Headphones" }]
                current: Persist.data.haloVoice ?? "off"
                onPicked: id => Persist.data.haloVoice = id
            }
        }
        SetRow {
            icon: "graphic_eq"
            title: "How it sounds"
            description: Voice.status.tts === "piper" ? "" : "Natural voice sets up Piper in a terminal (about 150 MB, no sudo)"
            Row {
                spacing: 8
                LSlider { width: 120; anchors.verticalCenter: parent.verticalCenter; icon: "speed"
                          value: ((Persist.data.haloVoiceRate ?? 1) - 0.7) / 0.7
                          onMoved: v => Persist.data.haloVoiceRate = Math.round((0.7 + v * 0.7) * 20) / 20 }
                Button { visible: Voice.status.tts !== "piper"; text: "Natural voice"; icon: "graphic_eq"; primary: true
                         onActivated: Quickshell.execDetached(["kitty", "--title", "Halo · natural voice", "--hold", Theme.lumenRoot + "/scripts/halo-voice-setup.sh"]) }
                Button { text: Voice.speaking ? "Stop" : "Test"; icon: Voice.speaking ? "stop" : "play_arrow"; enabled: Voice.canSpeak
                         onActivated: Voice.speaking ? Voice.stop() : Voice.say(Halo.greeting() + " This is how I sound.", true) }
            }
        }
        SetRow {
            icon: "record_voice_over"
            title: "Say my name as"
            description: "If the voice gets it wrong, spell it the way it sounds"
            Row {
                spacing: 8
                LField { width: 150; icon: "spatial_audio"; placeholder: Halo.you || "Your name"; text: Persist.data.haloSayName ?? ""; clearOnAccept: false
                         onAccepted: t => Persist.data.haloSayName = t.trim().slice(0, 40) }
                Button { text: "Hear it"; icon: "volume_up"; enabled: Voice.canSpeak
                         onActivated: Voice.say("Hi " + (Halo.you || "there") + ", how can I help?", true) }
            }
        }
        SetRow {
            icon: "headset_mic"
            title: "Microphone"
            description: (Persist.data.haloMic ?? "auto") === "auto" ? "The laptop's mic while Bluetooth headphones are on, so they keep their sound quality"
                                                               : "Bluetooth headphones switch to mono while they listen"
            Segmented {
                width: 260
                options: [{ id: "auto", label: "Automatic" }, { id: "headset", label: "Headphones' mic" }]
                current: Persist.data.haloMic ?? "auto"
                onPicked: id => Persist.data.haloMic = id
            }
        }
        SetRow {
            icon: "graphic_eq"
            title: "Recognition"
            readonly property var have: Voice.status.models ?? []
            readonly property string pick: Persist.data.haloStt ?? "balanced"
            description: pick === "fast" ? "Quickest, but mishears names and accents"
                       : pick === "best" ? "Most accurate; wakes the discrete GPU while you talk"
                       : "Accurate for most accents, and quick"
            Row {
                spacing: 8
                Segmented {
                    width: 280
                    options: [{ id: "fast", label: "Fast" }, { id: "balanced", label: "Balanced" }, { id: "best", label: "Best" }]
                    current: Persist.data.haloStt ?? "balanced"
                    onPicked: id => Persist.data.haloStt = id
                }
                Button {
                    visible: (Voice.status.models ?? []).indexOf(Persist.data.haloStt ?? "balanced") < 0
                    text: "Copy command"; icon: "content_copy"
                    onActivated: {
                        const f = { fast: "ggml-base.en.bin", balanced: "ggml-small.en-q5_1.bin", best: "ggml-large-v3-turbo-q5_0.bin" }[Persist.data.haloStt ?? "balanced"];
                        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh",
                            "curl -L -o ~/.local/share/lumen/whisper/" + f + " https://huggingface.co/ggerganov/whisper.cpp/resolve/main/" + f + "\n"]);
                    }
                }
            }
        }
        SetRow {
            icon: "forum"
            title: "Listen for a follow-up"
            description: "Reply after a spoken answer without the shortcut"
            LSwitch { enabled: Voice.canListen; checked: Persist.data.haloConversation ?? false; onToggled: Persist.data.haloConversation = !checked }
        }
    }

    Group {
        title: "On its own"
        SetRow {
            icon: "wb_sunny"
            title: "Morning brief"
            description: "At the first unlock: weather, classes, events, what came in overnight"
            LSwitch { checked: Persist.data.haloMorning ?? false; onToggled: Persist.data.haloMorning = !checked }
        }
        SetRow {
            icon: "inbox"
            title: "While you were away"
            description: "Back after 10 minutes or more: what you missed"
            LSwitch { checked: Persist.data.haloAway ?? false; onToggled: Persist.data.haloAway = !checked }
        }
        SetRow {
            icon: "nights_stay"
            title: "Evening wrap-up"
            description: "Screen time, what's unread, tomorrow's first event"
            Segmented {
                width: 300
                options: [{ id: "", label: "Off" }, { id: "20:00", label: "8 pm" }, { id: "21:30", label: "9:30 pm" }, { id: "23:00", label: "11 pm" }]
                current: Persist.data.haloWrapUp ?? ""
                onPicked: id => Persist.data.haloWrapUp = id
            }
        }
        SetRow {
            icon: "stethoscope"
            title: "Keep an eye on this computer"
            description: "Speaks up once about a runaway app, low disk, overheating or a crash"
            LSwitch { checked: Persist.data.haloDoctor ?? false; onToggled: Persist.data.haloDoctor = !checked }
        }
        Repeater {
            model: Persist.data.haloDoctorIgnore ?? []
            SetRow {
                required property string modelData
                icon: "visibility_off"
                title: modelData
                description: "Never mentioned as a hog"
                Button { text: "Mention again"; onActivated: Persist.data.haloDoctorIgnore = (Persist.data.haloDoctorIgnore ?? []).filter(a => a !== modelData) }
            }
        }
        SetRow {
            icon: "self_improvement"
            title: "Break nudges"
            description: "After about an hour at the screen"
            LSwitch { checked: Persist.data.haloBreaks ?? false; onToggled: Persist.data.haloBreaks = !checked }
        }
        SetRow {
            visible: !!Persist.data.haloBirthday
            icon: "cake"
            title: "Your birthday: " + Qt.formatDate(new Date(2000, +(Persist.data.haloBirthday ?? "01-01").slice(0, 2) - 1, +(Persist.data.haloBirthday ?? "01-01").slice(3)), "d MMMM")
            Button { text: "Forget it"; onActivated: Persist.data.haloBirthday = "" }
        }
    }

    Group {
        title: "Memory"
        SetRow {
            icon: "bookmarks"
            title: Halo.memory.length ? "Remembering " + Halo.memory.length + (Halo.memory.length === 1 ? " thing" : " things") : "Nothing remembered yet"
            description: "Say “remember that…”. Kept on this computer, and used in answers only while this is on."
            LSwitch { checked: Persist.data.haloUseMemory ?? false; onToggled: Persist.data.haloUseMemory = !checked }
        }
        Repeater {
            model: Halo.memory
            SetRow {
                required property var modelData
                icon: "bookmark"
                title: modelData.text
                description: "Since " + Qt.formatDate(new Date(modelData.at), "d MMM yyyy")
                Button { text: "Forget"; onActivated: Halo.forgetItem(modelData) }
            }
        }
    }

    Group {
        visible: Halo.reminders.length > 0
        title: "Reminders"
        Repeater {
            model: Halo.reminders
            SetRow {
                required property var modelData
                required property int index
                icon: "alarm"
                title: modelData.text
                description: Planner.whenLabel(modelData.at, false)
                Button { text: "Remove"; onActivated: Halo.removeReminder(index) }
            }
        }
    }
}
