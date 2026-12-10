# Bollard Herdr for iOS and iPadOS

Keep one agent’s conversation open on iPhone or iPad. Other agents fold into status cards, including streams open in other desktop windows. Tap a card to switch. Each conversation expands directly beneath its own header. Tap the open header to fold it again. Streams keep their place in the vertical stack as you rotate or unfold your phone.

<p><img src="docs/images/bollard-dashboard-compact.png" width="240" alt="Compact dashboard with folded Marketing above the expanded Work stream" /> <img src="docs/images/bollard-dashboard-wide.png" width="390" alt="Tablet-width accordion with Work expanded beneath its header" /></p>

*SwiftUI layout previews at phone and tablet widths, rendered on macOS with sample streams.*

## Try the two-stream demo

1. Open [BollardPreview.xcodeproj](BollardPreview/BollardPreview.xcodeproj) in Xcode with an iOS 18 or later simulator installed.
2. Select **BollardPreview**, choose an iPhone or iPad and press **Run**. The preview uses local sample data and requires no SSH login.
3. Type a draft in Work and scroll its conversation. Tap the amber Marketing card and start an answer. Use the gear menu to simulate a disconnect and reconnect. Tap the send arrow to submit the answer. Tap Work to return to its draft.

## Open your real agents

In **Bollard Herdr**, tap the **gear** in the system toolbar and choose **Manage hosts** to add or reconnect JumpBox. The title shows the selected stream, its role and its host. On iPhone Duo, the toolbar moves between the side and the top as the device changes pose. The chat/terminal switch and the conversation actions, including available ports, use the same bar. When the bar is on the side, the expanded conversation scrolls behind it and the message field uses the width below its buttons. A disconnected selection stays pinned until it returns or you choose another agent.

On the unfolded Duo or a regular-width iPad, tap **Split streams** in the system toolbar to open two equal panes. In landscape they sit side by side. In portrait the left group moves to the top and the right group to the bottom. The toolbar icon and move arrows follow the orientation. Each group keeps its expanded conversation. Tap a header’s arrow to move that stream to the opposite pane. In landscape split mode the information pane fits short readings and scrolls longer lists. Tap inside a conversation to use its toolbar actions. Folding the Duo returns to one column. Unfolding restores your split, and **Use one screen** turns it off.

**Green** means ready for your next message. **Amber** means the agent or one of its helpers needs a decision. **Questions** opens above the active chat when a request arrives, with Heeler’s native answer buttons. Tap the **Conversation ▾** menu and choose **Questions** to see every pending request for that stream. Questions stays open while the agent or a helper still needs an answer. When the last request clears, the full conversation returns automatically. You can also choose **Conversation** at any time. The same menu offers shortcuts to earlier and newer messages when available. A lone helper’s answers open directly. When several helpers are waiting, tap **Answer here** beside the one you want. The amber shortcut in the composer header also opens Questions. Choose a reply or enter text when the agent offers a text field. The main chat and its message field stay underneath. You can message the lead while a helper waits. If the lead is waiting in a terminal dialog, **Send** holds your draft until it can receive chat. **Cancel** keeps the draft. You can also choose **Decline & send** on a Codex command, **Interrupt & send** on a Codex question that can be interrupted, or **Chat about this** when the agent offers it. Editing the queued text, leaving the stream, or disconnecting cancels the pending send. For agents without inline controls, the pane says so and can show terminal context.

In the message header, tap the branch or change counts to open Git changes. Tap the model or thinking level on the right to change it. A clock marks a queued change while the agent is busy.

Open **Gear → Settings → Appearance** to adjust reading size. **Chat → Text Size** applies to messages, agent replies and the text you’re typing. At the standard iOS text size, the smallest choice is 8 pt. **Information Pane → Text Size** sets the size for Agent, Containers and Branch separately from Chat. It defaults to 12 pt.

While typing, tap the keyboard-down button beside **!** to hide the keyboard and keep your draft in the same stream.

Use the expanded stream’s toolbar for **Docker**, **Docs / Files / Git**, **Tests / Review**, or **Show stream info**. The information pane stays inside that stream’s accordion. It sits beside the chat when there is room and overlays part of the chat on smaller screens. Tap the person icon for **Agent**, the box for **Containers** (status, published ports and memory), or the branch for **Branch** (current branch and changes). In **Containers**, tap a port badge to copy the host address and port. The arrow beside a web port opens the service in the device’s default browser. The device needs a route to the Docker host, such as Wi-Fi or VPN. **Refresh** updates the selected reading. Tools read the selected checkout on demand. Folded cards use the host’s reported status and show the pending request when available.

### Add a stream

Tap **+** in the dashboard toolbar to add a stream. **Existing** opens a running conversation on the selected host. **New** lets you browse for a Git repository and choose a new worktree, an existing stream worktree, or a saved stream branch to recover. Pick the role and agent before tapping **Create stream** or **Open stream**. The host uses its installed Bollard workflow tools, including its usual handoff and Docker setup. In split mode, **Open in** lets you choose the destination pane.

## Install the fork alongside Heeler

Open `Heeler.xcodeproj` and run the **Heeler** scheme. The installed app is **Bollard Herdr**. Its bundle ID is `io.github.bruno-morel.bollard-herdr`, and widgets and notifications share `group.io.github.bruno-morel.bollard-herdr.shared`. Agent and widget links use `bollard-herdr://`. The standalone preview has its own `.preview` bundle ID.

For a device build, sign the app and both embedded extensions with the same Apple Developer team. Enable Push Notifications on the app and register the shared App Group for all three targets. Add your host in Bollard on first launch. Heeler’s saved credentials belong to its own installation.

Remote notifications and Live Activity pushes require a relay authorized for the Bollard bundle ID. The inherited hosted relay serves upstream Heeler. The Bollard Host Helper uses a separate relay for each registered device and preserves existing Heeler deliveries. See [JumpBox push setup](relay/README.md#private-jumpbox-relay). Foreground Core requests work without a push registration.

## Development

[BollardDashboard](Packages/BollardDashboard) contains the shared SwiftUI view and its sample state. [BollardPreview](BollardPreview) is a small app that runs the same view independently of Heeler. Run the state tests on a Mac with Xcode and Swift 6:

```sh
swift test --package-path Packages/BollardDashboard
```

Choose **Product → Test** in the BollardPreview scheme to run the inline-reply UI test on an iPhone or iPad simulator.

The Xcode projects are checked in. After editing a project specification, regenerate it with XcodeGen:

```sh
make generate
xcodegen generate --spec BollardPreview/project.yml
```

The next integration milestone is to select two existing Herdr Core terminals through Heeler and show their conversations and blocked requests side by side. Bind each stream by host and terminal identity. Verify that a focus change or reconnect preserves its draft and that an answer goes only to the request the user selected. Exercise the flow on iPhone and iPad before enabling live replies.

## Upstream

This fork starts from [Heeler at e13cfad](https://github.com/ZingerLittleBee/Heeler/tree/e13cfad3944c2b67b193f41e295ba65f7fa1f4c9) and retains its [Apache-2.0 license](LICENSE) and third-party notices. The installation links below are for upstream Heeler. The Bollard prototype runs from Xcode.

---

<div align="center">

<img src="docs/images/logo.png" width="96" alt="Heeler logo" />

# Heeler

<a href="https://apps.apple.com/us/app/id6797263135"><img src="https://toolbox.marketingtools.apple.com/api/badges/download-on-the-app-store/black/en-us?size=250x83" alt="Download on the App Store" height="40" /></a>
<a href="https://testflight.apple.com/join/aXSxRn4r"><img src="docs/images/testflight-badge.svg" alt="Available on TestFlight" height="40" /></a>

**The iPhone and iPad console for the coding agents running on your own machines.**

Works with [Herdr TUI](https://herdr.dev), the Herdr desktop app (Herdr Core), Tmux, and Rex.

[![GitHub stars](https://img.shields.io/github/stars/ZingerLittleBee/Heeler?style=flat-square&color=E8B923&logo=github&logoColor=white)](https://github.com/ZingerLittleBee/Heeler/stargazers)
[![CI](https://img.shields.io/github/actions/workflow/status/ZingerLittleBee/Heeler/ci.yml?branch=main&label=CI&style=flat-square)](https://github.com/ZingerLittleBee/Heeler/actions/workflows/ci.yml)
[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-6F42C1?style=flat-square)](LICENSE)
[![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white&style=flat-square)](https://www.swift.org)
[![iOS](https://img.shields.io/badge/iOS-18%2B-000000?logo=apple&logoColor=white&style=flat-square)](https://developer.apple.com/ios/)

<a href="https://trendshift.io/repositories/151670?utm_source=repository-badge&amp;utm_medium=badge&amp;utm_campaign=badge-repository-151670" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/repositories/151670" alt="ZingerLittleBee%2FHeeler | Trendshift" width="250" height="55"/></a>

English | [简体中文](./README-zh.md) | [繁體中文](./README-zh-TW.md) | [日本語](./README-ja.md)

</div>

---

Heeler is a free, independent, open-source agent console and **Herdr mobile client** for Claude Code, Codex, and other coding Agents on iPhone and iPad. Agents keep running on your own machines in Herdr TUI, the Herdr desktop app (Herdr Core), Tmux, or Rex, and Heeler connects to them over SSH, so your code never passes through our servers. See which Agent needs you, answer in native Chat or the real terminal, and get an encrypted notification the moment one goes Blocked or Done.

**[Website](https://heelerapp.com)** · **[Quick Start](#adding-a-machine)** · **[Documentation](https://docs.heelerapp.com)** ([Pairing](https://docs.heelerapp.com/pairing) · [Tmux](https://docs.heelerapp.com/tmux) · [Windows](https://docs.heelerapp.com/windows-setup)) · [Privacy](PRIVACY.md) · [Changelog](CHANGELOG.md)

## Screenshots

| Agent Console | Chat | Live terminal |
| --- | --- | --- |
| <img src="docs/images/console-iphone.png" width="240" alt="Agent Console listing Agents across Hosts with their status on iPhone" /> | <img src="docs/images/chat-iphone.png" width="240" alt="Chat showing an Agent's conversation as native messages on iPhone" /> | <img src="docs/images/live-terminal-iphone.png" width="240" alt="Agent's live terminal with Direct Input on iPhone" /> |

| Live Activity | Usage | Widgets |
| --- | --- | --- |
| <img src="docs/images/live-activity-iphone.png" width="240" alt="Lock-screen Live Activity tracking Agents on iPhone" /> | <img src="docs/images/usage-iphone.png" width="240" alt="Usage tab with 30 days of estimated API cost, Usage Limits, and a daily chart on iPhone" /> | <img src="docs/images/widgets-iphone.png" width="240" alt="Home Screen with Usage and Usage Limits widgets in small and medium sizes on iPhone" /> |

<details>
<summary>More screenshots</summary>

| Keyboard | Changes | Terminals |
| --- | --- | --- |
| <img src="docs/images/agent-iphone.png" width="240" alt="Agent Direct Input with shortcuts and a full Terminal Keyboard on iPhone" /> | <img src="docs/images/changes-iphone.png" width="240" alt="Changes listing a Checkout's staged and unstaged files on iPhone" /> | <img src="docs/images/terminal-iphone.png" width="240" alt="Terminals tab listing shell panes by Host and Workspace on iPhone" /> |

| Skills | Hosts | Lock Screen widgets |
| --- | --- | --- |
| <img src="docs/images/skills-iphone.png" width="240" alt="Composer Skills suggestions on iPhone" /> | <img src="docs/images/hosts-iphone.png" width="240" alt="Hosts tab listing each machine with its Servers and latency on iPhone" /> | <img src="docs/images/widgets-lock-iphone.png" width="240" alt="Lock Screen with Usage and Usage Limits accessory widgets on iPhone" /> |

</details>

<a href="docs/ipad-screenshots.md"><img src="docs/images/windowed-ipad.png" width="760" alt="Heeler in a floating iPad window" /></a>

[View iPad screenshots](https://heelerapp.com/ipad)

## Features

- **Console**: every Agent on every machine in one live list, sorted with Blocked first and filterable by Host.
- **Chat**: an Agent's conversation as native messages, with buttons to answer a Blocked Agent. For Claude Code, Codex, Pi, Oh My Pi, Grok Build, OpenCode, Antigravity CLI, Droid, Amp, and Devin CLI on macOS and Linux, and for fewer programs on native Windows. [Chat guide](https://docs.heelerapp.com/chat)
- **Live terminal**: the Agent's real terminal, rendered by libghostty with native scrollback and selection, and a plain shell in the Agent's directory.
- **Notifications and Live Activities**: an end-to-end encrypted push when an Agent goes Blocked or Done, and your Agents on the Lock Screen and Dynamic Island. The relay cannot read the content. [Privacy](PRIVACY.md)
- **Usage**: Claude Code, Codex, and Antigravity CLI Usage Limits with their reset times, up to 30 days of Token Usage with its estimated API cost, and Home Screen and Lock Screen widgets. [Usage guide](https://docs.heelerapp.com/usage)
- **Composer**: draft with the full iOS keyboard or by voice, then Send once. The tools keyboard adds Agent control keys, Skills, and Snippets, and you can attach a photo or a file up to 64 MiB. [Voice Input guide](https://docs.heelerapp.com/voice-input)
- **Reach from anywhere**: Tailscale, ZeroTier, EasyTier, and tailcat are built into the app, so the phone needs no VPN app. A Jump Host covers machines you cannot route to, and a Host can have several routes. [Overlay networks](https://docs.heelerapp.com/overlay-networks) · [Jump Host](https://docs.heelerapp.com/vps-jump-host-setup) · [Routes](https://docs.heelerapp.com/host-routes)
- **Also**: QR pairing, Worktrees, a Changes view of staged and unstaged files, a read-only Files browser and localhost Port Preview (macOS/Linux), Hand Off between Agents, 30 themes, and iPad with Magic Keyboard shortcuts, multiwindow, and drag and drop.

## Installation

Install Heeler from the [App Store](https://apps.apple.com/us/app/id6797263135) or [TestFlight](https://testflight.apple.com/join/aXSxRn4r). The machine needs SSH turned on and one of these backends:

| Backend | Runs on | Guide |
| --- | --- | --- |
| [Herdr TUI](https://herdr.dev/docs/install/) | macOS, Linux | [Pair by scanning](https://docs.heelerapp.com/pairing) |
| Herdr TUI 0.9.3 or newer | Native Windows | [Windows setup](https://docs.heelerapp.com/windows-setup) |
| Herdr desktop app or Herdr Core | macOS, Linux, native Windows | [Connect Herdr Core](https://docs.heelerapp.com/herdr-core) |
| Tmux 3.3 or newer | macOS, Linux | [Connect Tmux](https://docs.heelerapp.com/tmux) |
| Rex (Heeler 0.1.21+ on macOS/Linux, 0.1.24+ for native Windows and New Terminal) | macOS, Linux, native Windows | [Connect Rex](https://docs.heelerapp.com/rex) |

## Adding a machine

Turn on the machine's OpenSSH server first (macOS: **System Settings > General > Sharing > Remote Login**).

**Scan a Pairing Code.** On a macOS or Linux machine running Herdr TUI (Herdr 0.7.5 or newer, Node 20 or newer), run:

```bash
herdr plugin install ZingerLittleBee/Heeler --ref plugin --yes
herdr plugin action invoke heeler.pair
```

Scan the code it shows and the machine is added as a Host, with its addresses, host key fingerprint, and SSH key in place. On a machine without Herdr, such as one that runs only Herdr Core or Tmux, `npx -y heeler-pair@latest` shows the same code (Node 20 or newer, Heeler 0.1.21+). [Pairing guide](https://docs.heelerapp.com/pairing)

**Or enter the address.** This works for every backend. In **Hosts**, tap **+**, enter the address and your SSH user, and Heeler lists what the machine runs: Herdr TUI, Herdr Core, each Tmux server, and Rex. One Host can carry several of them. [Connect Herdr Core](https://docs.heelerapp.com/herdr-core) · [Connect Tmux](https://docs.heelerapp.com/tmux) · [Connect Rex](https://docs.heelerapp.com/rex) · [Windows setup](https://docs.heelerapp.com/windows-setup)

**Away from home.** Reach the machine over a built-in [overlay network](https://docs.heelerapp.com/overlay-networks) ([Tailscale](https://docs.heelerapp.com/tailscale), [ZeroTier](https://docs.heelerapp.com/zerotier), [EasyTier](https://docs.heelerapp.com/easytier), [tailcat](https://docs.heelerapp.com/tailcat)), a [Jump Host](https://docs.heelerapp.com/vps-jump-host-setup), or [Cloudflare Tunnel](https://docs.heelerapp.com/cloudflare-tunnel), and give the Host [several routes](https://docs.heelerapp.com/host-routes) so it works at home and away.

## How it connects

Heeler needs only SSH access and a running backend: no server changes, and no extra packages to connect.

- **Herdr TUI**: Herdr's JSON API over stream-local forwarding to `herdr.sock`, with terminals on an SSH PTY. OpenSSH allows the forwarding by default, though [SELinux on Fedora or RHEL](https://docs.heelerapp.com/selinux) can deny it.
- **Herdr Core**: one framed link to the core's socket.
- **Tmux**: control mode, attached per Pane alongside your desktop clients, with Agent status reported by Claude Code hooks, Pi/Oh My Pi extensions, and the optional Host Helper.
- **Rex**: one WebSocket link to a running Rex server (over its Unix socket on macOS/Linux, or Rex's stdio bridge on native Windows), plus one channel per open terminal. Heeler never starts a Rex server. On native Windows, Rex Chat supports Claude Code, Grok Build, Pi, and Oh My Pi.

On macOS and Linux Hosts, notifications, Live Activities, and Usage come from the [Heeler plugin](plugin/README.md) on Herdr TUI and from the optional Host Helper on Herdr Core, Tmux, and Rex. [Update the plugin and Host Helper](https://docs.heelerapp.com/updates)

Private keys are generated on the device and stay in the Keychain. A Host's key is pinned by its Pairing Code or confirmed by fingerprint on first connect. The decisions behind the transport are recorded in [`docs/adr/`](docs/adr).

## Opening an Agent from another app

```text
heeler://agent?host=my-mac&session=work&pane=w1%3Ap1
```

`host` is a saved Host's address or name (case is ignored), `session` is the Herdr session (leave it out for the default), and `pane` is the pane id (leave it out to open the Console). Percent-encode each value, with `%20` for a space rather than `+`. A Tmux pane id (`%` and a number) is looked up among the Tmux Hosts, where `session` is the socket name. A Rex pane id, `<session id>/<block id>`, is looked up among the Rex Hosts, and its link leaves `session` out, since a Rex Host has none. Any other pane id is looked up among the Herdr TUI Hosts, and only when none matches, among the Herdr Core Hosts, where `session` is the Herdr Core session. A link that matches no saved Host, or more than one, opens the Console.

## Contributing

Heeler is SwiftUI on iOS 18+, with SSH from the repository-local `Packages/HeelerSSH` (libssh2 and OpenSSL) and terminal rendering from [libghostty-spm](https://github.com/lakr233/libghostty-spm). Issues and PRs are welcome: [CONTRIBUTING.md](CONTRIBUTING.md) covers layout, build, test, and conventions.

## Status

Released on the [App Store](https://apps.apple.com/us/app/id6797263135).
It is not yet available in every country or region; where it is missing, the
[TestFlight](https://testflight.apple.com/join/aXSxRn4r) build stays available.
Built for personal use first and shaped by daily driving, so expect rough edges and
fast iteration. Not affiliated with the Herdr project.
