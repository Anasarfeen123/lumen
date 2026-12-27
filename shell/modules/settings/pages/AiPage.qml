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
            title: Ai.provider === "off" ? "Answers" : "Answers from " + (page.info.label ?? "").replace(/^This /, "this ")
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
            visible: Voice.status.tts === "kokoro"
            icon: "person"
            title: "Voice"
            Segmented {
                width: 320
                options: [{ id: "af_heart", label: "Heart" }, { id: "am_michael", label: "Michael" }, { id: "bf_emma", label: "Emma" }, { id: "bm_george", label: "George" }]
                current: Voice.voiceName
                onPicked: id => { Persist.data.haloVoiceName = id; Voice.say("Hi, this is how I sound.", true); }
            }
        }
        SetRow {
            icon: "graphic_eq"
            title: "How it sounds"
            description: Voice.status.tts === "kokoro" ? "" : "Natural voice downloads about 200 MB in a terminal (no sudo), then works offline"
            Row {
                spacing: 8
                LSlider { width: 120; anchors.verticalCenter: parent.verticalCenter; icon: "speed"
                          value: ((Persist.data.haloVoiceRate ?? 1) - 0.7) / 0.7
                          onMoved: v => Persist.data.haloVoiceRate = Math.round((0.7 + v * 0.7) * 20) / 20 }
                Button { visible: Voice.status.tts !== "kokoro"; text: "Natural voice"; icon: "graphic_eq"; primary: true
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
            readonly property string pick: Persist.data.haloEars ?? "auto"
            readonly property bool best: have.includes("parakeet")
            description: pick === "fast" ? "Smallest, but mishears names and accents"
                       : pick === "balanced" ? "Whisper small: little memory, fair with accents"
                       : best ? "Parakeet: best with accents and noise; 1.3 GB of memory while you talk"
                       : "Parakeet makes about half the mistakes (660 MB download)"
            Row {
                spacing: 8
                Segmented {
                    width: 280
                    options: [{ id: "auto", label: "Accurate" }, { id: "balanced", label: "Light" }, { id: "fast", label: "Lightest" }]
                    current: Persist.data.haloEars ?? "auto"
                    onPicked: id => Persist.data.haloEars = id
                }
                Button {
                    visible: (Persist.data.haloEars ?? "auto") === "auto" && !(Voice.status.models ?? []).includes("parakeet")
                    text: "Get it"; icon: "download"
                    onActivated: Quickshell.execDetached(["kitty", "--hold", Theme.lumenRoot + "/scripts/halo-voice-setup.sh", "ears"])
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
    }

    // ── the internet (scripts/halo-web.py) ──
    property var web: ({ key: false, searx: "" })
    property string webMsg: ""
    Process { id: webStatus; running: true; command: [Theme.lumenRoot + "/scripts/halo-web.py", "status"]
              stdout: StdioCollector { onStreamFinished: { try { page.web = JSON.parse(text); } catch (e) {} } } }
    Process {
        id: webSet
        property string line: ""
        function put(what, text) { page.webMsg = ""; line = text; command = [Theme.lumenRoot + "/scripts/halo-web.py", what]; stdinEnabled = true; running = true; }
        onStarted: { write(line + "\n"); line = ""; stdinEnabled = false; }
        stderr: StdioCollector { onStreamFinished: page.webMsg = text.trim() }
        onExited: webStatus.running = true
    }
    Group {
        title: "Internet"
        SetRow {
            icon: "travel_explore"
            title: "Look things up online"
            description: (Persist.data.haloWeb ?? "ask") === "auto" ? "Also by itself, when an answer changes with time. Only your question is sent."
                       : Persist.data.haloWeb === "off" ? "Never" : "When you say “look up…”, or press Look it up. Only your question is sent."
            Segmented {
                width: 330
                options: [{ id: "auto", label: "When it helps" }, { id: "ask", label: "When I ask" }, { id: "off", label: "Never" }]
                current: Persist.data.haloWeb ?? "ask"
                onPicked: id => { Persist.data.haloWeb = id; Persist.data.haloWebOffered = true; }
            }
        }
        SetRow {
            visible: (Persist.data.haloWeb ?? "ask") !== "off"
            icon: "key"
            title: page.web.key ? "Tavily key saved" : "Search more"
            description: page.web.key ? "1000 searches a month are free" : "It works without a key, but the free searches run out quickly on a shared network. A free key from app.tavily.com gives 1000 searches a month."
            Row {
                spacing: Theme.space.s2
                LField { id: webKey; visible: !page.web.key; width: 220; icon: "key"; placeholder: "tvly-…"; input.echoMode: TextInput.Password; onAccepted: t => webSet.put("key", t) }
                Button { text: page.web.key ? "Remove key" : "Save"; onActivated: page.web.key ? webSet.put("key", "") : webKey.accepted(webKey.text) }
            }
        }
        SetRow {
            visible: (Persist.data.haloWeb ?? "ask") !== "off"
            icon: "dns"
            title: "Your own SearXNG"
            description: page.web.searx ? page.web.searx + ", asked first" : "If you run one, it's asked first. It needs JSON turned on in its settings."
            Row {
                spacing: Theme.space.s2
                LField { id: webHome; visible: !page.web.searx; width: 220; icon: "dns"; placeholder: "http://server:8080"; onAccepted: t => webSet.put("searx", t) }
                Button { text: page.web.searx ? "Remove" : "Save"; onActivated: page.web.searx ? webSet.put("searx", "") : webHome.accepted(webHome.text) }
            }
        }
        SetRow { visible: page.webMsg !== ""; icon: "info"; title: page.webMsg }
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
