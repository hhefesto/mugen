{
  description = "mugen: Victor Taelin's UniiChat (one chat that never ends, its memory a binary summary tree) in Bend 2, as a terminal app";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  # Bend 2, upstream's (bendlang/bend; its `default` package is the release
  # archive, clang on its PATH). Until 2026-10-22 it was the ft-kernels
  # fork, pinned with ana; mugen used nothing only the fork had.
  inputs.bend2 = {
    url = "github:bendlang/bend";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # UniiChat itself, the reference: its prompt.txt is ours word for word, and
  # its Memory.ts drives the differential test (tools/memdiff).  Bumping it
  # is deliberate, and gated by that test.
  inputs.uniichat = {
    url = "github:VictorTaelin/uniichat";
    flake = false;
  };

  # bend-frp's flake has the Bend whose `--verdict` works in a build: Bend
  # 2.0.39 with BendTT's kernel built in the store (Lean v4.34.0). Only the
  # check `laws` uses it (bend/PROOF.bend: the prompt cache's arithmetic,
  # an agent's log read from its end);
  # mugen itself is built by bend2 above.
  inputs.bend-frp.url = "github:hhefesto/bend-frp";

  outputs =
    { self, nixpkgs, bend2, uniichat, bend-frp }:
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
          # Google's Antigravity CLI, for a Gemini model (Agy.bend: on the
          # Gemini API key only): nixpkgs' package at the version it was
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
          copycheck = bendBinary pkgs "copycheck" "tests/CopyCheck.bend";
          askcheck = bendBinary pkgs "askcheck" "tests/AskCheck.bend";
          metacheck = bendBinary pkgs "metacheck" "tests/MetaCheck.bend";
          tailcheck = bendBinary pkgs "tailcheck" "tests/TailCheck.bend";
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
          # the tools around the sources, in Bend (bend/tools): Prompts.bend
          # from the pinned UniiChat, defs put before their callers, `+`
          # marks where the checker asks (with the pinned bend on its PATH)
          promptsgen = bendBinary pkgs "promptsgen" "tools/PromptsGen.bend";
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
          # Memory.bend against UniiChat's own Memory.ts, step for step
          memdiff =
            pkgs.runCommand "memdiff"
              {
                nativeBuildInputs = [
                  pkgs.bun
                  pkgs.jq
                  pkgs.diffutils
                ];
              }
              ''
                export HOME=$TMPDIR
                UNIICHAT=${uniichat} MEMDRIVE=${self.packages.${system}.memdrive}/bin/memdrive \
                  MEMGEN=${self.packages.${system}.memgen}/bin/memgen \
                  MEMDIFF_DIR=$TMPDIR/memdiff bash ${./tools/memdiff}/run.sh 5000 1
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
            pkgs.runCommand "scenarios"
              {
                nativeBuildInputs = [
                  pkgs.bun
                  pkgs.jq
                  pkgs.procps
                  pkgs.diffutils
                  pkgs.util-linux
                  # (a ! command's terminal of its own: tests/scenarios/term)
                  pkgs.tmux
                  # (an Emacs in batch, writing to mugen: tests/scenarios/emacs)
                  pkgs.emacs-nox
                ];
              }
              ''
                export HOME=$TMPDIR
                for wire in claude api; do
                  WIRE=$wire MUGEN=${self.packages.${system}.mugen-unwrapped}/bin/mugen SCENARIOS_DIR=$TMPDIR/scenarios-$wire \
                    CASES=${./tests/scenarios} MUGEN_EL=${elSrc} bash ${./tools}/scenarios.sh
                done
                touch $out
              '';
          # Tools.bend (shell, read, write, edit) against UniiChat's own Machine.ts;
          # Diff.bend, Text.bend and Json.bend against its text_diff, Clip.ts and JSON
          goldens =
            pkgs.runCommand "goldens"
              {
                nativeBuildInputs = [
                  pkgs.bun
                  pkgs.util-linux
                ];
              }
              ''
                export HOME=$TMPDIR UNII_DIR=$TMPDIR/unii
                bun ${./tools/golden}/gen.ts ${uniichat} > cases.jsonl
                bun ${./tools/golden}/diff.ts ${uniichat} >> cases.jsonl
                ${self.packages.${system}.golden}/bin/golden cases.jsonl | tee result
                tail -1 result | grep -q "^PASS: \([0-9]*\) / \1$"
                bun ${./tools/golden}/tools.ts ${uniichat} > tools.jsonl
                mkdir work
                ${self.packages.${system}.toolcheck}/bin/toolcheck tools.jsonl $(realpath work) 2> /dev/null | tee result2
                tail -1 result2 | grep -q "^PASS: \([0-9]*\) / \1$"
                touch $out
              '';
          # Prompts.bend is UniiChat's own prompts, word for word
          # (bend/tools/PromptsGen.bend makes it anew from the pinned UniiChat)
          prompts = pkgs.runCommand "prompts" { nativeBuildInputs = [ pkgs.diffutils ]; } ''
            ${self.packages.${system}.promptsgen}/bin/promptsgen ${uniichat} > Prompts.bend
            diff -u ${./bend/Prompts.bend} Prompts.bend
            touch $out
          '';
          # View.merge against Memory.merge on random views of any shape
          merge =
            pkgs.runCommand "merge"
              {
                nativeBuildInputs = [ pkgs.bun ];
              }
              ''
                export HOME=$TMPDIR
                bun ${./tools/memdiff}/merge.ts ${uniichat} 1 300 > cases.jsonl
                ${self.packages.${system}.mergecheck}/bin/mergecheck cases.jsonl | tee result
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
            bend src/PROOF.bend --verdict 2>&1 | tee result
            grep -qx "ALL PROOFS CHECK" result
            touch $out
          '';
          # agy's wire (bend/tests/AgyCheck.bend): its events read as Claude
          # Code's, a message as agy takes it, its arguments, its workspace
          agy = pkgs.runCommand "agy" { } ''
            ${self.packages.${system}.agycheck}/bin/agycheck | tee result
            grep -qx "PASS: \([0-9]*\) / \1" result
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
        promptsgen = {
          type = "app";
          program = "${self.packages.${system}.promptsgen}/bin/promptsgen";
          meta.description = "promptsgen UNIICHAT_DIR > bend/Prompts.bend";
        };
      });

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          # bend, plus what the tools around it use: bun runs UniiChat's own
          # TypeScript for the differential tests and the goldens
          default = pkgs.mkShell {
            # UniiChat's source, for tools/memdiff and tools/golden
            UNIICHAT = "${uniichat}";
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
