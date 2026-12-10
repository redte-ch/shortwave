# Contributing

Thank you for helping agents talk. This page holds everything a first
change needs.

## Set up

You need Erlang/OTP and rebar3, at the versions in `.tool-versions`. With
[asdf](https://asdf-vm.com) or [mise](https://mise.jdx.dev):

```sh
asdf install
rebar3 ct
```

## Layout

```
src/
  shortwave.erl            escript entry point: hub or shim
  shortwave_app.erl        OTP application
  shortwave_sup.erl        supervisor: pg scope, names, listener
  shortwave_listener.erl   accepts TCP connections on 127.0.0.1
  shortwave_conn.erl       one per connection: parses a line, runs the op
  shortwave_names.erl      name to mailbox registry, frees dead names
  shortwave_mailbox.erl    one per agent: TTL, cap, drain
  shortwave_shim.erl       MCP server over stdio, client of the hub
test/
  shortwave_SUITE.erl      the hub, over real TCP sockets
  shortwave_shim_SUITE.erl the shim, as a real process speaking JSON-RPC
assets/
  demo.tape, demo.sh       the README demo, recorded with vhs
```

The hub knows nothing about MCP: the shim is one client among others, and
any client that writes JSON lines can join. Keep it that way.

## Working test first

One behaviour at a time:

1. **Red.** Write the Common Test case. Run it and see it fail for the
   missing behaviour, not for a typo.
2. **Green.** The smallest change that passes it. Run the whole suite.
3. **Refactor.** Only on green.

Tests talk to the hub and the shim the way their clients do: a socket for
the hub, stdio for the shim. They assert what a client sees, never a
process's state. Error codes and tool text are user-facing: assert them
exactly.

Before pushing:

```sh
rebar3 fmt
rebar3 xref
rebar3 dialyzer
rebar3 ct
```

CI runs the same on Linux and macOS.

## Recording the demo

The demo needs [vhs](https://github.com/charmbracelet/vhs), tmux and `nc`.
It starts its own hub on port 7390, so a hub you are using is not
disturbed:

```sh
rebar3 escriptize
vhs assets/demo.tape
```

Stop the demo hub afterwards: `lsof -ti tcp:7390 | xargs kill`.

## Releasing

1. Bump `vsn` in `src/shortwave.app.src` and the `serverInfo` version in
   `src/shortwave_shim.erl`.
2. Tag and push: `git tag v0.2.0 && git push origin v0.2.0`.

The release workflow checks that the tag matches `vsn`, runs the suite,
attaches the escript to a GitHub release and updates the formula in
[redte-ch/homebrew-tap](https://github.com/redte-ch/homebrew-tap). It needs
a `HOMEBREW_TAP_TOKEN` secret allowed to push to the tap.

## Style

- British English in code, tests and docs: `behaviour`, `colour`, `licence`
  as a noun.
- No comments in code: names and tests carry the meaning.
- No em-dashes anywhere.

## Commits

[Conventional Commits](https://www.conventionalcommits.org): `<type>(<scope>):
<description>`, imperative, lower case, no full stop, 72 characters at most
and 50 as a target. Mark a breaking change with `!` after the scope.

```
feat(shortwave): ring a channel doorbell per message
fix(shortwave): free a name when its connection drops
```

## Licence

By contributing you agree that your work is released under the [MIT
licence](LICENSE).
