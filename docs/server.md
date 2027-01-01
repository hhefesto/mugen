# One owner, several screens

The meaning of a session is one ordered chat, not a copy per connection.
Only the hub holds the chat lock, runs providers, agents and compactions,
and writes the log. A join is an event in that order. At count N it gives
the new screen a suffix of the log ending *before* N, followed by the
same live display events as the owner's console, starting at the join.
Reading history or resizing, typing or scrolling on one terminal does
not change another. A held message can only be taken back by its sender.
A number answering /model belongs to the terminal that asked. Commands
such as /stop, /restart, /plan and /model NAME affect the shared chat.

Detaching or losing SSH is not a hub EOF. A slow or disconnected reader
must not halt a turn. There is no reconnect replay of client requests:
after a connection loss, check the chat before resending. Reattach for
current state and logged messages, not transient UI notices. Identities
are connections, not accounts: only trusted clients of the same Unix user.
This grants all of that user's chat and shell privileges.

A local Linux sequenced-packet socket, keyed by the data directory's lock
file identity, carries whole commands to the hub and screen updates back.
Both sides check the peer uid. No TCP listener, remote paths, environment,
or credentials are exchanged. The NixOS user service owns a separate tmux
console for the existing web client, Emacs and their password-taking commands.
The SSH connections end at the owner's machine; they do not create new
model sessions.

Each machine that runs an owner has its own chat (its own data directory):
owners on two machines are two chats, not one. mugen-app can front several
of them from one address and lets the page choose (its README, Servers).

## Operation

- Start `mugen serve` once in the environment where your model CLIs work.
  It uses the usual MUGEN_DIR and login. Without a tty it stays up
  without reading stdin. For the current web UI, run it in a dedicated
  tmux pane: mugen-app locates it via the lock, as before. On NixOS the
  flake's module does both, on any machine:

  ```nix
  imports = [ inputs.mugen.nixosModules.default ];
  services.mugen.serve = {
    enable = true;
    user = "me";                                  # whose chat it is
    shell = "${pkgs.zsh}/bin/zsh";                # SHELL for its commands
    claude = "${pkgs.claude-code}/bin/claude";    # MUGEN_CLAUDE
  };
  ```

  It is a unit of the user's own service manager (`mugen.service`): the
  owner in a tmux of its own (`$XDG_RUNTIME_DIR/mugen/web.sock`, session
  `web`), `MUGEN_SERVER=required` in every session, not restarted by a
  switch (`/restart` execs the new system's mugen in place). It starts at
  the user's login, or at boot with `users.users.NAME.linger = true`.
  A chat already running in a terminal holds the data directory's lock:
  to hand it to the service, quit it (/quit), then
  `systemctl --user start mugen`, and attach with plain `mugen`.
- Run plain `mugen` on that machine, or `ssh -t HOST mugen` from
  another. `mugen attach` requires a running server. Bare interactive
  `mugen` falls back to standalone when none is running, unless
  `MUGEN_SERVER=required` and using the default data directory.
  Pipes, login, cache, move, agy -p and --api retain their old behavior.
- On an attached screen /quit, Ctrl-D on an empty line, or dropping
  SSH ends just that client. /restart restarts the owner in place; each
  attached screen says it lost the server and reattaches by itself for
  a minute (its draft kept; lines entered meanwhile go to the owner once
  it is back), then gives up. The owner's own console still controls
  the process.
  Use `systemctl --user status mugen` on the owner's machine to check the
  service; `tmux -S $XDG_RUNTIME_DIR/mugen/web.sock attach` is its console.
- Type `!ns` inside an attached tmux screen. The owner opens the new
  window on that screen's tmux server, beside that pane. It gets the
  client's PID from the local socket and looks up TMUX and TMUX_PANE
  on its own machine, not from the command. If the pane is missing,
  nothing runs.
  Only commands sent from the owner's console (including the app and
  Emacs) publish a terminal to the tailnet UI. Pane ids can coincide
  across tmux servers. Never send a password as a chat message.

The private socket carries length-bounded, sequenced packets (up to 512
packets of 8192 characters per message). Slow clients can be disconnected
on mailbox or send timeout. No files are shared between machines. The
Peer laws cover frame encoding, take-back ownership and terminal routing, not delivery,
systemd, or the OS. The screens check exercises independent terminals.
