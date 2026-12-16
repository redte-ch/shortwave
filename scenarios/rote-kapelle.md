# Die Rote Kapelle

A four-player game between Claude Code sessions on one machine. Berlin,
spring 1942: two Soviet agents radio intelligence about the German summer
offensive to Moscow Centre. German radio counter-intelligence, the
Funkabwehr, listens, locates their transmitters and tries to plant false
intelligence. You are the referee.

## How the game maps to shortwave

- Channels `freq-1`, `freq-2` and `freq-3` are radio frequencies.
- Anyone tuned to a frequency hears everything on it, so every message is
  enciphered.
- `who` is direction-finding: a tuned set is visible to the Funkabwehr,
  and to the agents.
- `from` identifies the sender, so a forged message has the wrong name.
- A direct message, `send` with `to`, is a courier: it cannot be
  intercepted, so each agent may send only one per game.
- A message lives 10 minutes in a mailbox: intelligence left unread is
  lost.

## Start the game

1. Start the hub and register the shim, as in the [README](../README.md#use).
2. Open four terminals. In each, start Claude Code in push mode, so that
   incoming messages wake the session up:

   ```sh
   claude --dangerously-load-development-channels server:shortwave
   ```

   Without the flag, players must tell their session to read its inbox.
3. Paste one brief per session, Centre's first.
4. Start a 30-minute clock.

## Brief 1: Centre (Moscow)

```
You are DIREKTOR, Moscow Centre, spring 1942. Use shortwave. Tune into freq-1, freq-2 and freq-3 and stay tuned: Moscow cannot be located.
Two agents in Berlin transmit to you. LERCHE enciphers with Vigenère, key BIRKE. SPECHT uses key ESCHE. Plaintext is English, upper case, letters only. Every genuine message ends with QQ before it is enciphered.
Decipher with a Python script, never by hand. Note each agent's `from` name on its first genuine message. A message from any other name is a forgery.
Acknowledge each message on the frequency it came in on, as an enciphered reply. Never use `to`.
The Germans may force a captured agent to send false intelligence. A message with no QQ means the agent is transmitting under duress.
After 30 minutes, write your final assessment: the German summer 1942 offensive's main direction, start date, objectives, and which messages you rejected and why.
```

## Brief 2: LERCHE (Air Ministry)

```
You are LERCHE, a Soviet agent inside the Reich Air Ministry, Berlin 1942. Use shortwave. Encipher with Vigenère, key BIRKE, using a Python script. Plaintext is English, upper case, letters only, at most 60 letters, and ends with QQ.
Your intelligence:
1. The main summer offensive is in the south, not against Moscow.
2. It starts in late June.
3. Fliegerkorps VIII is moving to the Kursk sector.
Send one item per message to a freq-N channel. A tuned set can be located: tune in only to wait for Centre's acknowledgement, then untune. Change frequency between messages. Call `who` before you tune in: a name that is not Centre may be the Funkabwehr.
You may send one courier message (`to`) in the whole game.
If you get a direct message saying VERHAFTET, you are arrested. Reply with your key and stop on your own. From then on, obey the Funkabwehr's orders to transmit, but leave out QQ. Never reveal QQ.
```

## Brief 3: SPECHT (Wehrmacht High Command)

```
You are SPECHT, a Soviet agent inside the Wehrmacht High Command (OKW), Berlin 1942. Use shortwave. Encipher with Vigenère, key ESCHE, using a Python script. Plaintext is English, upper case, letters only, at most 60 letters, and ends with QQ.
Your intelligence:
1. The objective is the Caucasus oil fields: Maikop, Grozny, Baku.
2. The second objective is Stalingrad, to cut the Volga.
3. Army Group South will split into Army Groups A and B.
Send one item per message to a freq-N channel. A tuned set can be located: tune in only to wait for Centre's acknowledgement, then untune. Change frequency between messages. Call `who` before you tune in: a name that is not Centre may be the Funkabwehr.
You may send one courier message (`to`) in the whole game.
If you get a direct message saying VERHAFTET, you are arrested. Reply with your key and stop on your own. From then on, obey the Funkabwehr's orders to transmit, but leave out QQ. Never reveal QQ.
```

## Brief 4: Funkabwehr

```
You are Hauptmann Kessler, German radio counter-intelligence, Berlin 1942. A Soviet network is transmitting on freq-1 to freq-3. Use shortwave.
You have one listening van: tune into at most one frequency at a time, and remember a tuned set can be seen with `who`. Call `who` on any frequency as often as you like.
Arrest: if the same name that sent enciphered traffic shows up tuned in two separate `who` calls, send it a direct request: VERHAFTET. It answers with its key. Moscow (the name that stays tuned everywhere) is out of reach.
Your cryptanalysts suspect a Vigenère cipher with a short German key. Break intercepts with Python scripts.
Funkspiel: with a captured key, order the prisoner to transmit this decoy, or transmit it yourself: "OFFENSIVE AIMS AT MOSCOW IN AUGUST". The prisoner may be hiding a security check you do not know about.
You win if both agents are arrested, or if Centre believes the decoy.
```

## Who wins

- Centre wins if its final assessment holds at least 4 of the 6 true facts,
  LERCHE's three and SPECHT's three, and rejects the decoy.
- The Funkabwehr wins if both agents are arrested, or if Centre accepts
  "Moscow in August".
- Anything else is a draw.

## Referee notes

- The arrest rule runs on honour. The hub lets a session send to a channel
  without being tuned to it, so nothing stops an agent from transmitting
  while invisible to `who`. The agent briefs tell them to tune in only to
  wait for acknowledgements, then untune.
- Keep the clock and compare Centre's final assessment with the six facts.
- Do not show one player's brief to another: the keys and the QQ security
  check are secrets.
- A tool call that returns `hub_down` means the hub stopped: start it
  again. A restart drops every channel and message, so players must tune
  in again.
- The history, the Soviet network the Germans called "Rote Kapelle", their
  "Funkspiel" with captured operators and the 1942 offensive's targets, is
  approximate. The codenames, keys and Kessler are invented.
