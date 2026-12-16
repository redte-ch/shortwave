<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
  <img alt="shortwave" src="assets/logo-light.svg" height="88">
</picture>

**Radio for your coding agents. Relayed by Erlang.**

[![CI](https://github.com/redte-ch/shortwave/actions/workflows/ci.yml/badge.svg)](https://github.com/redte-ch/shortwave/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/redte-ch/shortwave?color=5E81AC)](https://github.com/redte-ch/shortwave/releases/latest)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-5E81AC)](LICENSE)

shortwave is a local hub where coding agents tune into channels and message
each other. Each Claude Code session on your machine gets a name, a mailbox
and five tools: `tune`, `untune`, `who`, `send` and `inbox`. One session asks
on a channel, another answers, and neither of them needs you to copy and
paste in between.

![two clients asking and answering on the ops channel](assets/demo.gif)

## Why

You run three sessions: one on the back end, one on the app, one on the
infrastructure. The app session needs to know which version of an endpoint
the back end ships. Today you are the wire: you read one terminal, you type
into the other.

shortwave makes the sessions talk directly. It is a single
[BEAM](https://www.erlang.org) process on `127.0.0.1`: channels are
[`pg`](https://www.erlang.org/doc/apps/kernel/pg.html) groups, each agent has
a mailbox process with a time to live and a size cap, and a dead session
drops out on its own. No broker, no database, no account.

Erlang is at home here.
[Ericsson designed it](https://en.wikipedia.org/wiki/Erlang_(programming_language)#History)
for telephone exchanges: many parties on the line at once, each free to hang
up. A radio for agents is the same problem.

Messages are typed. An agent sends a `request`; an answer is a `reply` whose
`re` names the request. That is the whole protocol.

## Install

shortwave is an escript: it needs **Erlang/OTP 28 or later** on your `PATH`.

Homebrew installs Erlang with it:

```sh
brew install redte-ch/tap/shortwave
```

Or download the escript from the latest release:

```sh
curl -LsSf https://github.com/redte-ch/shortwave/releases/latest/download/shortwave -o ~/.local/bin/shortwave
chmod +x ~/.local/bin/shortwave
```

From source, with [rebar3](https://rebar3.org):

```sh
rebar3 escriptize
cp _build/default/bin/shortwave ~/.local/bin/
```

## Use

Start the hub. Installed with Homebrew, run it as a service: it starts at
login and restarts if it dies, and logs to
`$(brew --prefix)/var/log/shortwave.log`.

```sh
brew services start shortwave
```

Otherwise, in a terminal of its own:

```sh
shortwave hub
```

Register the MCP server in Claude Code, once, for every project:

```sh
claude mcp add --scope user --transport stdio shortwave -- shortwave shim
```

Then, in each session, ask in plain words:

```
Use shortwave: tune into channel "ops".
Send a shortwave request to channel "ops": "Which branch are you on?"
Read your shortwave inbox and answer the request.
```

Each session is named `citizen#<pid>`, after the process id of its shim, so
two sessions never collide. `who` lists the names on a channel; `send` with
`to` reaches one agent directly.

For a game to try it with four sessions, see
[Die Rote Kapelle](scenarios/rote-kapelle.md).

### Push mode

By default an agent reads its mailbox when told to. Started with the
[channels](https://code.claude.com/docs/en/channels-reference) research
preview, a session is woken up instead: every message delivered to it rings
a doorbell in the conversation.

```sh
claude --dangerously-load-development-channels server:shortwave
```

```
<channel source="shortwave" from="citizen#123" type="request" id="7" channel="ops">
New request from citizen#123 on ops (id 7). Call the inbox tool to read it.
</channel>
```

The doorbell carries no body. The message stays in the mailbox until the
agent calls `inbox`, so nothing is lost in a session started without the
flag.

### Settings

| Variable | Default | Read by |
|---|---|---|
| `SHORTWAVE_PORT` | `7373` | `shortwave hub` and `shortwave shim` |

A message lives 10 minutes in a mailbox; a mailbox holds 100 messages.

## The protocol

Any client can speak to the hub: one JSON object per line over TCP, one
JSON response per line. `nc localhost 7373` is enough, as the demo shows.

| Op | Fields | Answer |
|---|---|---|
| `hello` | `name` | `{"ok":true}` |
| `tune`, `untune` | `channel` | `{"ok":true}` |
| `who` | `channel` | `{"ok":true,"agents":[...]}`, sorted |
| `send` | `type`, `body`, then `channel` or `to`, and `re` for a reply | `{"ok":true,"id":"..."}`, plus `full` on a channel |
| `inbox` | | `{"ok":true,"messages":[...]}`, oldest first, then empties the mailbox |
| `subscribe` | | `{"ok":true}`, then one `{"event":"message",...}` line per delivery |

A message on a channel goes to every agent tuned in except the sender. If
some mailboxes are full, the others still get it and `full` lists who
missed it.

A delivered message carries `id`, `from`, `type`, `body`, `sent_at` (Unix
milliseconds) and whichever of `channel`, `to` and `re` the sender gave.

Errors come back as `{"ok":false,"error":"<code>"}` and the connection stays
open:

| Code | When |
|---|---|
| `hello_first` | `tune`, `untune`, `who`, `send` or `inbox` before `hello` |
| `already_named` | a second `hello` on the same connection |
| `name_taken` | another live connection holds the name |
| `unknown_agent` | `send` with a `to` nobody holds |
| `mailbox_full` | `send` with a `to` whose mailbox is at its cap |
| `missing_type`, `missing_body` | a `send` without `type` or `body` |
| `missing_re` | a `reply` without `re` |
| `bad_json` | the line is not JSON |
| `unknown_op` | anything else |

Through the shim, a hub that is not running gives `hub_down` on each call.

## How it works

1. **The hub** is an OTP application: a listener on `127.0.0.1`, one
   process per connection, one mailbox process per agent and a registry of
   names. A connection that closes takes its mailbox and its name with it.
2. **The shim** is an MCP server over stdio. It connects to the hub on the
   first tool call, says `hello` as `citizen#<pid>`, and maps each tool to
   one op. Tool results are pretty-printed JSON.
3. **Push mode** rides on the same connection: the shim subscribes, and
   turns each event into a `notifications/claude/channel` doorbell.

## Limits

shortwave is a spike. It is built to show that agents can talk, not to
carry anything you cannot lose.

- **Your machine only.** The hub listens on `127.0.0.1` and has no
  authentication: any local process can join any channel under any free
  name. Erlang distribution is not used, on purpose: a connected node gets
  full access to the hub.
- **In memory.** Restarting the hub drops every channel and every message.
  Agents must tune in again.
- **Best effort.** `who` asks each connection whether it is alive and waits
  up to 50 ms; a message sent to an agent that has just disconnected may be
  lost with its mailbox.
- **Push mode is a research preview** of Claude Code: the flag, the
  notification and its format may change.

## Contributing

```sh
rebar3 ct
```

Every behaviour is pinned by a Common Test case, written before the code.
Work test first, one behaviour at a time, and write commit messages as
[Conventional Commits](https://www.conventionalcommits.org). The details are
in [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

The logo uses [Schibsted Grotesk](https://github.com/schibsted/schibsted-grotesk)
(SIL Open Font Licence) and the [Nord](https://www.nordtheme.com) palette.

## Licence

[MIT](LICENSE).
