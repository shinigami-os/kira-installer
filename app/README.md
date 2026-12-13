# kira-installer / app

The Kira Linux installer, a Quickshell (QML) app drawn like The Line's lock screen: one line across the screen, a
tick per step. Above the line the question and the machine (boot, CPU, memory, disks, network); below it the choice
and the answers given so far (click one to go back). Every key hint at the bottom is also a button. Sizes grow
gently with the screen (x1.15 at 1080p).
It replaces the former shell script, Rust/ratatui and Rust/Slint attempts.

```
shell.qml                    window, the line, question, machine, answers, hints, keys, leave dialog
launch.sh                    what the live medium runs (cage + qs -p)
backend/kira-install-backend probes + the real install (logic of the old install.sh, without prompts)
services/                    Theme, Anim (The Line's colours and motion), Installer (state + processes)
components/                  Page (a step: title, sub, hints, body), Entry (the compact field), LeaveDialog;
                             ListRow, Choice, Field, HoldButton come from TheLine.Ui
pages/                       one screen per step
```

Steps (one tick each on the line): welcome · keyboard · network · disk · how much of it · swap (partitions when
laid out by hand) · hostname · user · password · root · timezone · system · dev kits · review (hold to confirm) ·
install · done. The manual layout's state and plan live in `services/Partitions.qml`, its page is
`pages/PartitionsPage.qml`; the backend gets the plan as `KI_PLAN` (format at the top of the backend).

Try it without touching a disk (inside a Wayland session, with `quickshell` installed):

```sh
KI_DRY=1 qs -p kira-installer/app
```

The backend takes its answers as `KI_*` environment variables (never argv, so passwords stay out of `ps`) and
speaks `@progress N text`, `@error text`, `@done` on stdout. `KI_DRY=1` walks the stages without running anything.

Needs on the live medium: `quickshell`, `cage`, fonts Raleway + IBM Plex Mono, and what install.sh already needed
(`parted`, `e2fsprogs`, `dosfstools`, util-linux `lsblk`, `nmcli`, `efibootmgr`).
