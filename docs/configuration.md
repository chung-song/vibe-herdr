# Configuration

[← Back to vibe-herdr](../README.md)

Keep personal settings in `~/.config/herdr/plugins/config/ranolp.handsfree/`, outside the repository. Start from [examples/config.toml](../examples/config.toml).

```toml
whisper_model = "small"
language = "ko"
vad = "silero"
microphone = ""
input_gain = 1.0
min_speech_rms = 0.0
phase_accent = false
end_word = ""
```

| Setting | Behavior |
| --- | --- |
| `whisper_model` | Model used by a Whisper build; larger models use more memory. |
| `language` | Recognition language; `auto` lets the model detect it. |
| `vad` | Voice activity detector; the example selects Silero. |
| `microphone` | Device name or case-insensitive substring; empty uses the system input. |
| `input_gain` | Gain applied before the speech-level threshold. |
| `min_speech_rms` | Additional audio-level threshold; `0.0` disables it. |
| `phase_accent` | Optional pane accent changes while dictation is active. |
| `end_word` | Optional spoken override for automatic-mode submission. |

Models download on first use from upstream Hugging Face/GitHub URLs over HTTPS, without pinned checksums. The small multilingual model is roughly 487 MB on disk. The RMS threshold filters quiet audio; it does not cancel background speech or music.

Microphone, language, VAD, and model settings require a daemon restart. Both speech modes unload the model after dictation is off and in-flight work finishes. The next session loads it again; no fixed reload time is guaranteed.

## Space mode

Hold unmodified Space in Ghostty to record. When you release it, the configured voice detector checks that recording independently. It requires at least three 32 ms frames of speech within a 160 ms window. If the recording passes, the recognizer receives the entire clip, including pauses. Otherwise, nothing is transcribed or sent.

This check filters silence and isolated clicks. Very brief or quiet speech can be missed. If Silero is unavailable, the energy detector can mistake sustained noise for speech.

This mode does not use TypeSafe Jev. See [setup and permissions](setup.md) for short taps, keyboard interception, and recording readiness.

## Automatic mode

Automatic mode is tuned for Korean conversational turns. It uses voice activity detection to segment speech, then sends buffered transcripts to TypeSafe Jev to judge turn completion. Recognition can be configured for another language, but the completion rules have not been verified for other languages.

Put your own TypeSafe API key in `jev.key` inside the private plugin config directory. Set owner-only permissions:

```sh
chmod 600 ~/.config/herdr/plugins/config/ranolp.handsfree/jev.key
```

With dictation off, select `auto` using `prefix+shift+v`, then enable with `prefix+d`. Saying the configured `end_word` can force submission.

If the classifier fails or reports an incomplete turn, an unsent draft is still submitted after 15 seconds of silence, or 60 seconds when an end word is configured. Turning automatic dictation off discards pending, unsent speech. Switching focus preserves the original destination rather than sending an old draft to the newly focused pane.

## Recognition hints

Put one spelling per line in `glossary.txt`; lines beginning with `#` are comments. The file is reread for each transcript. Hints do not guarantee a particular spelling. See [examples/glossary.txt](../examples/glossary.txt).

## Explicit corrections

Save a correction using the local binary:

```sh
HERDR_PLUGIN_CONFIG_DIR="$(herdr plugin config-dir ranolp.handsfree)" \
  target/release/herdr-handsfree add-correction "wrong text" "correct text"
```

Corrections live in `corrections.tsv` and are reread for each transcript in both modes. Matching is literal and case-sensitive. Edit an existing conflicting correction in the file. This does not train the model.

## Optional status display

Both indicators show `🎙 AUTO` or `🎙 SPACE` while dictation is on. They hide when dictation is off or the daemon is unavailable. They read the local status socket once per second without opening the microphone or contacting a network service. They do not change how Space is captured.

### macOS menu bar

From the repository root, compile [HandsfreeMode.swift](../scripts/HandsfreeMode.swift) with the Xcode Command Line Tools and run it in a terminal.

```sh
mkdir -p "$HOME/.local/bin"
swiftc -O scripts/HandsfreeMode.swift -o "$HOME/.local/bin/handsfree-mode"
"$HOME/.local/bin/handsfree-mode"
```

Press Control+C to stop the indicator. To start it at login instead, stop the terminal copy and run the following once in your macOS desktop session.

```sh
mkdir -p "$HOME/Library/LaunchAgents"
plist="$HOME/Library/LaunchAgents/local.vibe-herdr.mode.plist"
cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>Label</key><string>local.vibe-herdr.mode</string>
  <key>ProgramArguments</key><array><string>$HOME/.local/bin/handsfree-mode</string></array>
  <key>KeepAlive</key><true/>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
EOF
launchctl bootstrap "gui/$(id -u)" "$plist"
```

To stop automatic startup, run the following.

```sh
plist="$HOME/Library/LaunchAgents/local.vibe-herdr.mode.plist"
launchctl bootout "gui/$(id -u)" "$plist"
rm "$plist"
```

### Herdr tab bar

Install [handsfree-status.py](../scripts/handsfree-status.py) from the repository root. It requires Python 3.

```sh
mkdir -p "$HOME/.config/herdr"
install -m 755 scripts/handsfree-status.py "$HOME/.config/herdr/handsfree-status.py"
```

In `~/.config/herdr/config.toml`, add this entry to the existing `[ui]` section’s `tab_bar_right` array. Keep any other entries. Reload Herdr’s configuration.

```toml
tab_bar_right = [
  { type = "command", command = "~/.config/herdr/handsfree-status.py", interval_seconds = 1, timeout_seconds = 1 },
]
```

Both helpers accept `HANDSFREE_STATUS_SOCKET` for a custom socket path. The Python helper also honors `HERDR_PLUGIN_STATE_DIR`.

The optional pane accent is red during detected speech and orange during other active phases. Turning dictation off restores the existing theme. No status-bar modification is installed automatically.
