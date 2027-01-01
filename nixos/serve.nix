# services.mugen.serve: the chat's one owner (`mugen serve`, docs/server.md)
# as a service of the user's own service manager, on any NixOS machine.
#
#   imports = [ inputs.mugen.nixosModules.default ];
#   services.mugen.serve = {
#     enable = true;
#     user = "me";
#     shell = "${pkgs.zsh}/bin/zsh";
#     claude = "${pkgs.claude-code}/bin/claude";
#   };
#
# The owner runs in a tmux of its own (socket $XDG_RUNTIME_DIR/mugen/web.sock,
# session `web`), which is where mugen-app and Emacs find its pane (by the
# data dir's lock) and type. Terminals attach with plain `mugen`; with
# `required`, a bare `mugen` never starts a second, standalone chat on the
# default data dir. The unit is not restarted by a switch (that would cut a
# turn): /restart in the chat execs the new system's mugen in place.
# It starts with the user's service manager: at login, or at boot with
# `users.users.NAME.linger = true`.
self:
{ config, lib, pkgs, ... }:
let
  cfg = config.services.mugen.serve;
in
{
  options.services.mugen.serve = {
    enable = lib.mkEnableOption "mugen's chat owner (`mugen serve`) as a user service";
    user = lib.mkOption {
      type = lib.types.str;
      description = "The one user whose chat it is; the unit runs for no other.";
    };
    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "mugen's own package";
      description = "The mugen put on the system's PATH; the unit runs /run/current-system/sw/bin/mugen, so /restart takes a switch's new one.";
    };
    tmux = lib.mkOption {
      type = lib.types.package;
      default = config.programs.tmux.package or pkgs.tmux;
      defaultText = lib.literalExpression "config.programs.tmux.package";
      description = "The tmux the owner's console runs in (the one mugen-app types with).";
    };
    shell = lib.mkOption {
      type = lib.types.str;
      default = "${pkgs.bash}/bin/bash";
      defaultText = lib.literalExpression ''"''${pkgs.bash}/bin/bash"'';
      description = "SHELL for the owner: what its shell tool and `!` commands run in.";
    };
    claude = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = lib.literalExpression ''"''${pkgs.claude-code}/bin/claude"'';
      description = "MUGEN_CLAUDE: the Claude Code CLI to run; null looks `claude` up on PATH.";
    };
    path = lib.mkOption {
      type = lib.types.str;
      default = "/run/wrappers/bin:%h/.nix-profile/bin:/etc/profiles/per-user/${cfg.user}/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin";
      description = "PATH for the owner, as a login's: sudo's wrapper first (for `!` commands that ask a password), then the profiles.";
    };
    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = { MUGEN_DEBUG_DIR = "%h/src/llm-transcript"; };
      description = "More of the owner's environment (systemd specifiers allowed).";
    };
    required = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "MUGEN_SERVER=required in every session: a bare `mugen` attaches to this owner or fails, and never starts a standalone chat on the default data dir.";
    };
    size = lib.mkOption {
      type = lib.types.str;
      default = "-x 140 -y 42";
      description = "The console's size, as tmux new-session takes it.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    environment.sessionVariables = lib.mkIf cfg.required { MUGEN_SERVER = "required"; };

    systemd.user.services.mugen = {
      description = "Mugen chat owner and web console";
      wantedBy = [ "default.target" ];
      unitConfig.ConditionUser = cfg.user;
      # A switch must not cut a turn: /restart execs current-system's mugen.
      restartIfChanged = false;
      serviceConfig = {
        Type = "forking";
        WorkingDirectory = "%h";
        RuntimeDirectory = "mugen";
        RuntimeDirectoryMode = "0700";
        # As a login's: files mugen writes in repos and builds stay readable.
        UMask = "0022";
        PIDFile = "%t/mugen/tmux.pid";
        # Never a login's ssh or tmux: the owner's pane is its own.
        UnsetEnvironment = "SSH_CONNECTION SSH_CLIENT SSH_TTY TMUX TMUX_PANE";
        Environment =
          [
            "SHELL=${cfg.shell}"
            "PATH=${cfg.path}"
            "TERM=xterm-256color"
          ]
          ++ lib.optional (cfg.claude != null) "MUGEN_CLAUDE=${cfg.claude}"
          ++ lib.mapAttrsToList (k: v: "${k}=${v}") cfg.environment;
        ExecStart = pkgs.writeShellScript "mugen-owner" ''
          exec ${cfg.tmux}/bin/tmux -S "$XDG_RUNTIME_DIR/mugen/web.sock" \
            new-session -d -s web ${cfg.size} -P -F '#{pid}' \
            /run/current-system/sw/bin/mugen serve > "$XDG_RUNTIME_DIR/mugen/tmux.pid"
        '';
        Restart = "always";
        RestartSec = "15s";
      };
    };
  };
}
