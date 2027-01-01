{
  description = "mugen: one chat with an AI that never ends, its memory a binary summary tree, in Bend 2, as a terminal app";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  # Bend 2, upstream's (bendlang/bend; its `default` package is the release
  # archive, clang on its PATH). Until 2026-10-22 it was the ft-kernels
  # fork, pinned with ana; mugen used nothing only the fork had.
  inputs.bend2 = {
    url = "github:bendlang/bend";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # bend-frp's flake has the Bend whose `--verdict` works in a build: Bend
  # 2.0.39 with BendTT's kernel built in the store (Lean v4.34.0). Only the
  # check `laws` uses it (bend/PROOF.bend: the prompt cache's arithmetic,
  # an agent's log read from its end);
  # mugen itself is built by bend2 above.
  inputs.bend-frp.url = "github:hhefesto/bend-frp";

  # The UTF-8 decoder behind `mugen agy -p` (stdin can split a code
  # point between reads). Seed Bend's library offline on both architectures.
  inputs.bend-text = { url = "github:hhefesto/bend-text"; flake = false; };

  outputs =
    { self, nixpkgs, bend2, bend-frp, bend-text }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      lib = nixpkgs.lib;
      # What a build sees: the .bend sources and our effects' C and JS (a
      # prose edit rebuilds nothing).
      bendSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          (lib.fileset.fileFilter (f: f.hasExt "bend") ./bend)
          ./bend/effs
        ];
      };
      # the pinned bend command, telemetry off (upstream's launcher
      # otherwise checks for a newer release once a day)
      bendFor =
        pkgs:
        pkgs.writeShellScriptBin "bend" ''
          export BEND_NO_TELEMETRY=1
          exec ${bend2.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/bend "$@"
        '';
      # hunspell and its en_US dictionary, for the input's spellcheck
      # (bend/Spell.bend runs `hunspell -a -d en_US`)
      hunspellFor = pkgs: pkgs.hunspell.withDicts (d: [ d.en_US ]);
      # mugen's version, as Main.bend's mn.version says it (the one place it
      # lives): Emacs's package is named with it, and mugen.el's header must
      # say the same (the check elisp)
      mugenVersion =
        let
          ls = lib.splitString "\n" (builtins.readFile ./bend/Main.bend);
          i = lib.lists.findFirstIndex (l: l == "def mn.version() -> String:") null ls;
        in
        builtins.head (builtins.match "  \"([0-9.]+)\"" (builtins.elemAt ls (i + 1)));
      # Emacs's side (emacs/mugen.el): the file alone, not its tests
      elSrc = lib.fileset.toSource {
        root = ./emacs;
        fileset = ./emacs/mugen.el;
      };
      # A Bend 2 program compiled to a native binary (C via clang).
      bendBinary =
        pkgs: name: entry:
        pkgs.runCommand name { nativeBuildInputs = [ (bendFor pkgs) ]; } ''
          export HOME=$TMPDIR
          cp -r ${bendSrc}/bend src
          chmod -R u+w src
          ${lib.optionalString (entry == "Main.bend") ''
            # hhefesto-text@1.4.0.0, the same files as bend-text's #hub.
            export BEND_LIB=$TMPDIR/lib
            hub=$BEND_LIB/0xd540f80fb3fc67996fd02d84dd2be6c5
            mkdir -p "$hub"
            cp ${bend-text}/{hub/Package.bend,LICENSE,Case.bend,Uni.bend,Text.bend,Utf8.bend,PROOF.bend,PROPOSED.bend} "$hub/"
          ''}
          mkdir -p $out/bin
          bend src/${entry} -o $out/bin/${name}
        '';
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          bend = bendFor pkgs;
          mugen-unwrapped = bendBinary pkgs "mugen" "Main.bend";
          # the app: curl (>= 8.3, for --variable), coreutils and hunspell
          # (with en_US, for the spellcheck) on its PATH; after the PATH it
          # had, bash (Claude Code's launch, the watchdog) and util-linux
          # (setsid, for the shell tool), where the system has none. The
          # terminal is all mugen's own (bend/Screen.bend: the input, its keys
          # and history, the screen), so the wrapper only sets PATH.
          mugen = pkgs.runCommand "mugen" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
            makeWrapper ${self.packages.${system}.mugen-unwrapped}/bin/mugen $out/bin/mugen \
              --prefix PATH : ${lib.makeBinPath [ pkgs.curl pkgs.coreutils (hunspellFor pkgs) ]} \
              --suffix PATH : ${lib.makeBinPath [ pkgs.bash pkgs.util-linux ]}
          '';
          default = self.packages.${system}.mugen;
          # Google's Antigravity CLI, for a Gemini model (Agy.bend: on agy's
          # own sign-in): nixpkgs' package at the version it was
          # tried with (custom agents, eager MCP tools); unfree, allowed for
          # it alone, and in no other package. MUGEN_AGY names it, else `agy`
          # on PATH.
          agy =
            let
              unfree = import nixpkgs {
                inherit system;
                config.allowUnfreePredicate = p: lib.getName p == "antigravity-cli";
              };
              build = "1.5.21-5042421164277760";
              src = {
                x86_64-linux = {
                  path = "linux-x64/cli_linux_x64";
                  hash = "sha512-pR6DiOoreRy+My+H9P7m1y0jr0Vo+Rg/0blBC+i0KLed4uQWSMb09Q485dCQFhYJURreR8lGfDc6uEUp3jvc7w==";
                };
                aarch64-linux = {
                  path = "linux-arm/cli_linux_arm64";
                  hash = "sha512-bmishpmzrMSXbRa1W69XryMuPtgIMlbZOX0J/baGY3zLZ9rhObbc2Ma/nKU7732zzhXqw7rKaoskfDHNZgD6Ow==";
                };
              }.${system};
            in
            unfree.antigravity-cli.overrideAttrs (o: {
              version = "1.5.21";
              src = pkgs.fetchurl {
                url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${build}/${src.path}.tar.gz";
                inherit (src) hash;
              };
            });
          # M-x mugen: Emacs writes to the running mugen (emacs/mugen.el,
          # byte-compiled, in share/emacs/site-lisp; docs/emacs.md)
          emacs-mugen = pkgs.emacsPackages.trivialBuild {
            pname = "mugen";
            version = mugenVersion;
            src = elSrc;
            # its spellcheck runs mugen's own hunspell, with en_US
            postPatch = ''
              substituteInPlace mugen.el --replace-fail \
                '(defcustom mugen-spell-program "hunspell"' \
                '(defcustom mugen-spell-program "${hunspellFor pkgs}/bin/hunspell"'
            '';
          };
          # the Bend sides of the differential tests (tools/memdiff)
          memdrive = bendBinary pkgs "memdrive" "tests/MemDrive.bend";
          memgen = bendBinary pkgs "memgen" "tests/MemGen.bend";
          mergecheck = bendBinary pkgs "mergecheck" "tests/MergeCheck.bend";
          apicheck = bendBinary pkgs "apicheck" "tests/ApiCheck.bend";
          golden = bendBinary pkgs "golden" "tests/Golden.bend";
          toolcheck = bendBinary pkgs "toolcheck" "tests/ToolCheck.bend";
          spellcheck = bendBinary pkgs "spellcheck" "tests/SpellCheck.bend";
          helpcheck = bendBinary pkgs "helpcheck" "tests/HelpCheck.bend";
          findcheck = bendBinary pkgs "findcheck" "tests/FindCheck.bend";
          clipcheck = bendBinary pkgs "clipcheck" "tests/ClipCheck.bend";
          editcheck = bendBinary pkgs "editcheck" "tests/EditCheck.bend";
          emacscheck = bendBinary pkgs "emacscheck" "tests/EmacsCheck.bend";
          remindcheck = bendBinary pkgs "remindcheck" "tests/RemindCheck.bend";
          agycheck = bendBinary pkgs "agycheck" "tests/AgyCheck.bend";
          codexcheck = bendBinary pkgs "codexcheck" "tests/CodexCheck.bend";
          refusalcheck = bendBinary pkgs "refusalcheck" "tests/RefusalCheck.bend";
          restrictcheck = bendBinary pkgs "restrictcheck" "tests/RestrictCheck.bend";
          copycheck = bendBinary pkgs "copycheck" "tests/CopyCheck.bend";
          askcheck = bendBinary pkgs "askcheck" "tests/AskCheck.bend";
          metacheck = bendBinary pkgs "metacheck" "tests/MetaCheck.bend";
          tailcheck = bendBinary pkgs "tailcheck" "tests/TailCheck.bend";
          movecheck = bendBinary pkgs "movecheck" "tests/MoveCheck.bend";
          usagecheck = bendBinary pkgs "usagecheck" "tests/UsageCheck.bend";
          # the requests mugen's calls made before mugen kept them (0.35.0),
          # from Claude Code's transcripts, for /cache: `nix run
          # .#usage-import` (tools/usage-import.sh: jq takes each line's
          # fields, bend/tools/UsageImport.bend does the rest)
          usageimport = bendBinary pkgs "usageimport" "tools/UsageImport.bend";
          usage-import = pkgs.writeShellApplication {
            name = "usage-import";
            runtimeInputs = [
              pkgs.jq
              pkgs.findutils
              pkgs.coreutils
              pkgs.gnused
              pkgs.gnugrep
              self.packages.${system}.usageimport
            ];
            text = ''
              USAGE_JQ=${./tools/usage-import.jq} exec bash ${./tools/usage-import.sh} "$@"
            '';
          };
          # the tools around the sources, in Bend (bend/tools): defs put
          # before their callers, `+` marks where the checker asks (with the
          # pinned bend on its PATH)
          order = bendBinary pkgs "order" "tools/Order.bend";
          plus =
            pkgs.runCommand "plus" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
              makeWrapper ${bendBinary pkgs "plus" "tools/Plus.bend"}/bin/plus $out/bin/plus \
                --prefix PATH : ${lib.makeBinPath [ (bendFor pkgs) ]}
            '';
        }
      );

      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          # Memory.bend against the recorded memory, step for step
          # (tests/reference/memory)
          memdiff =
            pkgs.runCommand "memdiff"
              {
                nativeBuildInputs = [
                  pkgs.jq
                  pkgs.diffutils
                ];
              }
              ''
                export HOME=$TMPDIR
                REF=${./tests/reference/memory} MEMDRIVE=${self.packages.${system}.memdrive}/bin/memdrive \
                  MEMGEN=${self.packages.${system}.memgen}/bin/memgen \
                  MEMDIFF_DIR=$TMPDIR/memdiff bash ${./tools/memdiff}/run.sh
                touch $out
              '';
          # Api.bend and Compact.bend against a stand-in for curl
          api =
            pkgs.runCommand "api"
              {
                nativeBuildInputs = [
                  pkgs.bun
                  pkgs.jq
                ];
              }
              ''
                export HOME=$TMPDIR
                APICHECK=${self.packages.${system}.apicheck}/bin/apicheck APICHECK_DIR=$TMPDIR/apicheck \
                  bash ${./tools}/apicheck.sh
                touch $out
              '';
          # the app in pipe mode on both wires, against a stand-in for each
          # (Claude Code's CLI, curl), its output and store checked
          # (tests/scenarios)
          scenarios =
            let
              # Independent Nix sandboxes: process checks in stop/late/now
              # must not see another shard's processes. A single chat's
              # inputs and transcript comparisons stay in order.
              cases = lib.attrNames (lib.filterAttrs (_: kind: kind == "directory") (builtins.readDir ./tests/scenarios));
              n = lib.min 8 (builtins.length cases);
              indexed = lib.imap0 (i: name: { inherit name; shard = lib.mod i n; }) cases;
              batch = wire: i:
                let names = map (x: x.name) (builtins.filter (x: x.shard == i) indexed);
                in pkgs.runCommand "scenarios-${wire}-${toString i}" {
                  nativeBuildInputs = with pkgs; [ bun jq procps diffutils util-linux tmux emacs-nox ];
                  WIRE = wire;
                  CASES = ./tests/scenarios;
                  MUGEN_EL = elSrc;
                  MUGEN = "${self.packages.${system}.mugen-unwrapped}/bin/mugen";
                } ''
                  export HOME=$TMPDIR SCENARIOS_DIR=$TMPDIR/scenarios
                  bash ${./tools}/scenarios.sh ${lib.escapeShellArgs names} > "$out"
                  cat "$out"
                '';
              batches = lib.concatMap (wire: builtins.genList (batch wire) n) [ "claude" "api" ];
            in pkgs.runCommand "scenarios" { inherit batches; } ''
              cat $batches > "$out"
            '';
          # Tools.bend (shell, read, write, edit) against the recorded tools;
          # Diff.bend, Text.bend and Json.bend against the recorded text_diff,
          # Clip.ts and JSON (tests/reference: text.jsonl.xz, tools.jsonl)
          goldens =
            pkgs.runCommand "goldens"
              {
                nativeBuildInputs = [
                  pkgs.xz
                  pkgs.util-linux
                ];
              }
              ''
                export HOME=$TMPDIR
                xz -dc ${./tests/reference/text.jsonl.xz} > cases.jsonl
                ${self.packages.${system}.golden}/bin/golden cases.jsonl | tee result
                tail -1 result | grep -q "^PASS: \([0-9]*\) / \1$"
                mkdir work
                ${self.packages.${system}.toolcheck}/bin/toolcheck ${./tests/reference/tools.jsonl} $(realpath work) 2> /dev/null | tee result2
                tail -1 result2 | grep -q "^PASS: \([0-9]*\) / \1$"
                touch $out
              '';
          # the name: no file but README.md (its credit) names the program
          # mugen was ported from
          name = pkgs.runCommand "name" { } ''
            cd ${self}
            if grep -rIil 'u[n]ii' . | grep -vx './README.md'; then
              echo "name: the files above name the program mugen was ported from; only README.md may" >&2
              exit 1
            fi
            touch $out
          '';
          # View.merge against the recorded merges of random views of any
          # shape (tests/reference/merge.jsonl)
          merge = pkgs.runCommand "merge" { } ''
            export HOME=$TMPDIR
            ${self.packages.${system}.mergecheck}/bin/mergecheck ${./tests/reference/merge.jsonl} | tee result
            grep -qx 'PASS: 300 / 300' result
            touch $out
          '';
          # the spellcheck (Spell.bend: words, hunspell's answer, the fixes,
          # the underline, your words), the keys it, Shift-Tab and Home take,
          # and the real hunspell asked about a few words (with a words file
          # too)
          spell = pkgs.runCommand "spell" { nativeBuildInputs = [ (hunspellFor pkgs) ]; } ''
            ${self.packages.${system}.spellcheck}/bin/spellcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # /help names every command Tab completes and every key the screen
          # takes (bend/tests/HelpCheck.bend), and its pages hang together
          help = pkgs.runCommand "help" { } ''
            ${self.packages.${system}.helpcheck}/bin/helpcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # the chat's search: rows, the walk, the view, the paint, its keys
          # (bend/tests/FindCheck.bend)
          find = pkgs.runCommand "find" { } ''
            ${self.packages.${system}.findcheck}/bin/findcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # a copy's line says where the text went, and never claims the
          # clipboard when only tmux's buffer took it (VTE drops OSC 52);
          # the login's link likewise (bend/tests/ClipCheck.bend)
          clip = pkgs.runCommand "clip" { } ''
            ${self.packages.${system}.clipcheck}/bin/clipcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # the input's emacs keys: the region, the kills, undo, case, the keys as
          # terminals send them (bend/tests/EditCheck.bend)
          edit = pkgs.runCommand "edit" { } ''
            ${self.packages.${system}.editcheck}/bin/editcheck | tee result
            ! grep -q MISMATCH result
            [ "$(grep -c '^ok ' result)" = 27 ]
            touch $out
          '';
          # Emacs's asks (Emacs.bend), the velocity, the keys around them and
          # emacs mode's gate, the status line's speed, the asks taken from a
          # dir (bend/tests/EmacsCheck.bend)
          emacs = pkgs.runCommand "emacs" { } ''
            ${self.packages.${system}.emacscheck}/bin/emacscheck $TMPDIR/emacscheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # reminders (bend/tests/RemindCheck.bend): the times as written,
          # a /remind's words, the file, the due and the later, the texts
          remind = pkgs.runCommand "remind" { } ''
            ${self.packages.${system}.remindcheck}/bin/remindcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # the prompt cache (bend/tests/UsageCheck.bend): the share read, a
          # turn's start warm or cold, a request's line, a day's sums, the
          # chat's turns, /cache's page, the import's fields as requests
          usage = pkgs.runCommand "usage" { } ''
            ${self.packages.${system}.usagecheck}/bin/usagecheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # usage-import on transcripts of its own (tests/usage-import): jq's
          # fields, the day files, an import done again, a transcript gone
          usage-import = pkgs.runCommand "usage-import" { nativeBuildInputs = [ pkgs.diffutils ]; } ''
            USAGE_IMPORT=${self.packages.${system}.usage-import}/bin/usage-import bash ${./tests/usage-import}/run.sh $TMPDIR/w | tee result
            grep -qx "PASS: usage-import" result
            touch $out
          '';
          # the laws of the prompt cache's arithmetic and of an agent's log
          # read from its end (bend/LAWS.bend), proved (bend/PROOF.bend):
          # Bend's checker, then BendTT's kernel
          laws = pkgs.runCommand "laws" { nativeBuildInputs = [ bend-frp.packages.${system}.bend ]; } ''
            export HOME=$TMPDIR
            cp -r ${bendSrc}/bend src
            chmod -R u+w src
            set -o pipefail
            bend src/PROOF.bend --verdict 2>&1 | tee result
            grep -qx "ALL PROOFS CHECK" result
            if grep -q 'SOME PROOFS FAIL' result; then exit 1; fi
            touch $out
          '';
          # agy's wire (bend/tests/AgyCheck.bend): its events read as Claude
          # Code's, a message as agy takes it, its arguments, its workspace
          agy = pkgs.runCommand "agy" { } ''
            ${self.packages.${system}.agycheck}/bin/agycheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # One owner, three independent terminal clients and the web console.
          screens = pkgs.runCommand "mugen-screens" { nativeBuildInputs = [ pkgs.tmux pkgs.bun ]; } ''
            FAKE_API=${./tools/fakeapi.ts} MUGEN=${self.packages.${system}.mugen}/bin/mugen bash ${./tests/screens.sh}
            touch "$out"
          '';
          # A single Gemini prompt; the real app, an offline CLI stand-in
          agy-print = pkgs.runCommand "agy-print" { nativeBuildInputs = [ pkgs.jq pkgs.diffutils ]; } ''
            bash ${./tests/agy-print.sh} ${self.packages.${system}.mugen-unwrapped}/bin/mugen "$TMPDIR/test"
            touch $out
          '';
          # codex's wire (bend/tests/CodexCheck.bend): its events read as
          # Claude Code's, with the cache's share; its prompt, its arguments
          # and the wrapper's; OpenAI's models and the summaries'
          codex = pkgs.runCommand "codex" { } ''
            ${self.packages.${system}.codexcheck}/bin/codexcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # a Claude Code run's end (bend/tests/RefusalCheck.bend): a refusal
          # is `fail`, a summary's source kept and its slot let go, never
          # asked again every minute (12-15: seven of eight slots held so,
          # the turn stuck); not signed in, a quota, an overload as before
          refusal = pkgs.runCommand "refusal" { } ''
            ${self.packages.${system}.refusalcheck}/bin/refusalcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # where a vendor or its model restricted an answer
          # (bend/tests/RestrictCheck.bend): each vendor's signal (a refusal,
          # a safety filter, an answer stopped midway, one cut by length) on
          # Claude Code's lines and API bodies, none without one, no thinking
          # block read, the chat's line with no vendor's words
          restrict = pkgs.runCommand "restrict" { } ''
            ${self.packages.${system}.restrictcheck}/bin/restrictcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # copy mode (bend/tests/CopyCheck.bend): the point's moves, the
          # region and its text, the view, the edges' scroll, its keys
          copy = pkgs.runCommand "copy" { } ''
            ${self.packages.${system}.copycheck}/bin/copycheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # mugen's questions (bend/tests/AskCheck.bend): which lines of an
          # answer ask and which answers they offer, their quotes, and what
          # an answer does to the input
          ask = pkgs.runCommand "ask" { } ''
            ${self.packages.${system}.askcheck}/bin/askcheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # Metamorphism Design's words and verdicts (bend/tests/MetaCheck.bend):
          # what a /meta asks, why one can't start, when step 1 is ready, the
          # runs' records, the tasks and the texts
          meta = pkgs.runCommand "meta" { } ''
            ${self.packages.${system}.metacheck}/bin/metacheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # an agent's tab read from its log's end (bend/tests/TailCheck.bend):
          # the tail at every byte of a log and the rest, the whole log's
          # entries; the tab's tail at once, its rest in the background, the
          # whole log's blocks (the lines' part is proved: the check laws)
          tail = pkgs.runCommand "tail" { } ''
            ${self.packages.${system}.tailcheck}/bin/tailcheck $TMPDIR/w | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # `mugen move OLD` (bend/tests/MoveCheck.bend): the lines as
          # Move.bend makes them, and a data dir moved: its files the ones
          # Store writes for the kind "mugen", its indexes Store's own slot
          # for slot, the backup what the dir held (mv, sync and rmdir are
          # coreutils'; the scenario move runs the command and its refusals)
          move = pkgs.runCommand "move" { nativeBuildInputs = [ pkgs.coreutils ]; } ''
            ${self.packages.${system}.movecheck}/bin/movecheck $TMPDIR/w | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
            touch $out
          '';
          # emacs/mugen.el: its header's version is mugen's, it byte-compiles
          # with no warning, and its ERT tests pass (emacs/mugen-tests.el)
          elisp = pkgs.runCommand "elisp" { nativeBuildInputs = [ pkgs.emacs-nox ]; } ''
            export HOME=$TMPDIR
            cp ${./emacs}/mugen.el ${./emacs}/mugen-tests.el .
            grep -qx ';; Version: ${mugenVersion}' mugen.el
            emacs -Q --batch --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile mugen.el
            emacs -Q --batch -L . -l mugen-tests -f ert-run-tests-batch-and-exit
            touch $out
          '';
          # `mugen --version` says a MAJOR.MINOR.PATCH, and -V the same
          version = pkgs.runCommand "version" { } ''
            m=${self.packages.${system}.mugen-unwrapped}/bin/mugen
            $m --version | tee result
            grep -qxE 'mugen [0-9]+\.[0-9]+\.[0-9]+' result
            [ "$($m -V)" = "$(cat result)" ]
            $m --version --api | grep -q '^usage:'
            touch $out
          '';
        }
      );

      apps = forAllSystems (system: {
        default = {
          type = "app";
          program = "${self.packages.${system}.mugen}/bin/mugen";
          meta.description = "One chat that never ends, in the terminal";
        };
        bend = {
          type = "app";
          program = "${self.packages.${system}.bend}/bin/bend";
          meta.description = "The pinned Bend 2 compiler and checker";
        };
        order = {
          type = "app";
          program = "${self.packages.${system}.order}/bin/order";
          meta.description = "order FILE: calls to defs below; order --fix FILE: those defs moved up";
        };
        plus = {
          type = "app";
          program = "${self.packages.${system}.plus}/bin/plus";
          meta.description = "plus FILE: + marks put where the checker asks";
        };
      });

      # services.mugen.serve: the chat's owner (`mugen serve`) as a user
      # service, on any NixOS machine (nixos/serve.nix, docs/server.md)
      nixosModules.default = import ./nixos/serve.nix self;

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          # bend, plus what the tools around it use: bun runs the stand-ins
          # of the scenarios (tools/fakeapi.ts, tools/fakeclaude.ts)
          default = pkgs.mkShell {
            packages = [
              (bendFor pkgs)
              (hunspellFor pkgs)
              pkgs.bun
              pkgs.curl
              pkgs.jq
              # the scenario emacs's Emacs, in batch
              pkgs.emacs-nox
            ];
          };
        }
      );
    };
}
