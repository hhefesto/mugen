;;; mugen.el --- Write to the running mugen from Emacs  -*- lexical-binding: t; -*-

;; Copyright 2026 hhefesto
;; Author: hhefesto
;; Version: 0.48.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: tools, convenience
;; URL: https://github.com/hhefesto/mugen
;; SPDX-License-Identifier: Apache-2.0

;;; Commentary:

;; M-x mugen opens *mugen*, a buffer to write mugen's messages in, beside
;; mugen's own input: both work at once.  It finds the mugen of `mugen-dir'
;; ($MUGEN_DIR, else ~/.mugen) by its lock (lock: "pid N", "pane %P"), and
;; if none runs it says why and what to do (`s' there starts one in tmux).
;;
;; What Emacs asks, mugen reads from run/emacs/in/: one JSON object a file,
;; written as .NAME first and renamed to NAME.json once whole (mugen's
;; bend/Emacs.bend reads them five times a second, in their names' order).
;; mugen says how it is in run/state.json (the model, effort, speed, mode,
;; whether it works; "emacs": 1 when it reads Emacs at all), and keeps
;; run/emacs/driven ("pid N") while an Emacs writes its input (emacs mode).
;;
;; C-c ? in *mugen* lists the keys; docs/emacs.md is the manual.

;;; Code:

(require 'subr-x)
(require 'seq)

(defgroup mugen nil
  "Write to the running mugen from Emacs."
  :group 'tools
  :prefix "mugen-")

(defcustom mugen-dir (or (getenv "MUGEN_DIR") "~/.mugen")
  "The data dir of the chat to write to (mugen's MUGEN_DIR)."
  :type 'directory)

(defcustom mugen-program "mugen"
  "The mugen that \\[mugen-start] runs."
  :type 'string)

(defcustom mugen-tmux-program "tmux"
  "The tmux that runs mugen."
  :type 'string)

(defcustom mugen-return-sends nil
  "Non-nil: RET sends the message, as Enter does in mugen (M-RET is a new line)."
  :type 'boolean)

(defcustom mugen-chat-messages 40
  "How many of the chat's last messages \\[mugen-chat] shows."
  :type 'integer)

(defcustom mugen-refresh 1.0
  "Seconds between looks at mugen's state (the header line, the chat)."
  :type 'number)

(defcustom mugen-draft-delay 0.15
  "Idle seconds before the text goes to mugen's input, in emacs mode."
  :type 'number)

;;;; The spellcheck

(defcustom mugen-spell t
  "Non-nil: *mugen* checks your spelling as you write (`flyspell-mode').
It uses mugen's own spellcheck's dictionary and words: hunspell's
`mugen-spell-dictionary', and your words, `mugen-spell-words' (mugen's
/words and M-a), so a word known in one is known in the other."
  :type 'boolean)

(defcustom mugen-spell-program "hunspell"
  "The hunspell the spellcheck runs.
The flake's emacs-mugen names one that has en_US."
  :type 'string)

(defcustom mugen-spell-dictionary "en_US"
  "The spellcheck's dictionary, as mugen's own (en_US)."
  :type 'string)

(defcustom mugen-spell-words "~/.hunspell_en_US"
  "Your words, a word a line (hunspell's own list).
mugen's /words and M-a keep the same file."
  :type 'file)

(defface mugen-you '((t :inherit font-lock-keyword-face :weight bold))
  "Your messages, in the chat.")

(defface mugen-mugen '((t :inherit font-lock-function-name-face :weight bold))
  "mugen's answers, in the chat.")

(defface mugen-dim '((t :inherit shadow))
  "Dates and the header's quieter words.")

(defconst mugen-efforts '("low" "medium" "high" "xhigh" "max")
  "The efforts, the fastest answers first (mugen's /effort).")

(defconst mugen-speeds '("slow" "fast")
  "The speeds, round (mugen's /speed and Shift-Tab; fast is fast mode).")

(defconst mugen-models
  '("opus-5.5" "sonnet-5.5" "haiku-5.5"
    "gemini-4-carbon" "gemini-4-neon" "gemini-4-hydrogen"
    "gemini-4-argon" "gemini-3.8-flash" "gemini-3.1-pro" "fable-5.2"
    "gpt-6.3-astra" "gpt-6.2-sol" "gpt-6-luna")
  "The models `mugen-model' and `/model' offer.")

(defconst mugen-compactors
  '("auto" "haiku-5.5" "gpt-6-luna"
    "gemini-2.5-flash-lite" "gemini-3.1-flash-lite" "gemini-3.5-flash-lite"
    "gemini-4-hydrogen" "sonnet-5.5")
  "The summary models `mugen-compactor' and `/compactor' offer.")

(defconst mugen-commands
  '("/status" "/help" "/goal " "/halt" "/model" "/compactor" "/summaries" "/effort " "/speed " "/plan" "/auto"
    "/now" "/stop" "/version" "/tree" "/export" "/login" "/restart" "/remind " "/fresh " "/meta " "/cache" "/yes")
  "mugen's commands, for \\[mugen-command].")

;;;; Finding mugen

(defun mugen--file (&rest parts)
  "The file PARTS name under `mugen-dir'."
  (expand-file-name (string-join parts "/") mugen-dir))

(defun mugen--slurp (file)
  "FILE's text, or nil when it can't be read."
  (when (file-readable-p file)
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8))
        (insert-file-contents file))
      (buffer-string))))

(defun mugen--lock ()
  "The lock's fields, (:pid N :pane P), or nil."
  (when-let* ((text (mugen--slurp (mugen--file "lock"))))
    (let (pid pane)
      (dolist (line (split-string text "\n" t))
        (pcase (split-string line " " t)
          (`("pid" ,p) (setq pid (string-to-number p)))
          (`("pane" ,p) (setq pane p))))
      (when (and pid (> pid 0))
        (list :pid pid :pane pane)))))

(defun mugen--alive-p (pid)
  "Whether PID is a live mugen."
  (let ((comm (alist-get 'comm (ignore-errors (process-attributes pid)))))
    (and comm (string-match-p "mugen" comm))))

(defun mugen--state ()
  "mugen's run/state.json, an alist, or nil."
  (when-let* ((text (mugen--slurp (mugen--file "run/state.json"))))
    (ignore-errors
      (json-parse-string text :object-type 'alist :array-type 'list
                         :null-object nil :false-object nil))))

(defun mugen--where ()
  "`mugen-dir' as said to the user."
  (abbreviate-file-name (directory-file-name (expand-file-name mugen-dir))))

(defun mugen--find ()
  "The running mugen: a plist (:pid :pane :state), or a string saying why not."
  (let ((lock (mugen--lock))
        (dir (mugen--where)))
    (cond
     ((not (file-directory-p mugen-dir))
      (format "%s does not exist: no mugen ever ran with this data dir" dir))
     ((not lock)
      (format "%s/lock is missing: no mugen holds this chat" dir))
     ((not (mugen--alive-p (plist-get lock :pid)))
      (format "%s/lock names mugen %d, which is gone" dir (plist-get lock :pid)))
     (t
      (let ((state (mugen--state)))
        (if (and (numberp (alist-get 'emacs state))
                 (file-directory-p (mugen--file "run/emacs/in")))
            (append lock (list :state state))
          (format "mugen %s runs (pid %d) but takes no messages from Emacs: that needs mugen 0.24.0 or later"
                  (or (alist-get 'version state) "(an older one)")
                  (plist-get lock :pid))))))))

;;;; Asking mugen

(defvar mugen--seq 0 "This Emacs's asks so far, to order those of one millisecond.")

(defun mugen--ask (what &rest fields)
  "Ask mugen WHAT (the field \"do\"), with FIELDS (a plist of :KEY VALUE).
The ask is a JSON file in run/emacs/in, renamed into place once whole."
  (let* ((dir (mugen--file "run/emacs/in"))
         (name (format "%016d-%08d-%07d" (truncate (* 1000 (float-time)))
                       (setq mugen--seq (1+ mugen--seq)) (emacs-pid)))
         (tmp (expand-file-name (concat "." name ".json") dir))
         (json (json-serialize (append (list :do what) fields)))
         (coding-system-for-write 'utf-8-unix))
    (write-region json nil tmp nil 'silent)
    (rename-file tmp (expand-file-name (concat name ".json") dir) t)
    name))

(defvar-local mugen--conn nil "The mugen this buffer writes to: (:pid :pane :state).")

(defun mugen--need ()
  "The mugen to ask, still running; else a `user-error' saying so."
  (let ((found (mugen--find)))
    (when (stringp found)
      (user-error "mugen: %s (C-c C-r looks again, M-x mugen-start starts one)" found))
    (setq mugen--conn found)))

;;;###autoload
(defun mugen-send-string (text)
  "Send TEXT to the running mugen, as if typed in its input and sent."
  (mugen--need)
  (mugen--ask "send" :text text))

;;;; History (mugen's own: $MUGEN_DIR/history, a line a message)

(defvar-local mugen--history nil "Messages sent, the newest first.")
(defvar-local mugen--hist-at -1 "Where M-p and M-n are in the history (-1: the text written).")
(defvar-local mugen--hist-draft "" "The text written, kept while M-p walks the history.")

(defun mugen--history-read ()
  "mugen's history file, the newest first.
A message is a line, or a JSON string where a line would not do."
  (when-let* ((text (mugen--slurp (mugen--file "history"))))
    (let (out)
      (dolist (line (split-string text "\n" t))
        (push (if (string-prefix-p "\"" line)
                  (or (ignore-errors (json-parse-string line)) line)
                line)
              out))
      (seq-uniq out))))

(defun mugen--history-put (text)
  "Show history item TEXT, or the text written (TEXT nil)."
  (erase-buffer)
  (insert (or text mugen--hist-draft)))

(defun mugen-history-previous (n)
  "The message sent before, in place of the text (mugen's history: N back)."
  (interactive "p")
  (when (< mugen--hist-at 0)
    (setq mugen--history (mugen--history-read)
          mugen--hist-draft (buffer-string)))
  (let ((at (+ mugen--hist-at n)))
    (cond ((>= at (length mugen--history)) (message "mugen: no older message"))
          ((< at 0) (setq mugen--hist-at -1) (mugen--history-put nil))
          (t (setq mugen--hist-at at) (mugen--history-put (nth at mugen--history))))))

(defun mugen-history-next (n)
  "The message sent after, or back to the text written (N forward)."
  (interactive "p")
  (if (< mugen--hist-at 0)
      (message "mugen: this is the text you are writing")
    (mugen-history-previous (- n))))

(defun mugen-history-search ()
  "Pick a message sent before, with completion, in place of the text."
  (interactive)
  (let ((pick (completing-read "mugen history: " (mugen--history-read) nil t)))
    (erase-buffer)
    (insert pick)))

;;;; The buffer

(defun mugen-send ()
  "Send the text to mugen, as Enter does in mugen's own input."
  (interactive)
  (let ((text (string-trim-right (buffer-string))))
    (when (string-empty-p (string-trim text))
      (user-error "mugen: nothing to send"))
    (mugen-send-string text)
    (setq mugen--hist-at -1 mugen--hist-draft "")
    (erase-buffer)
    (message "mugen: sent (%d characters); C-/ brings the text back" (length text))))

(defun mugen-return ()
  "RET: a new line, or (with `mugen-return-sends') send."
  (interactive)
  (if mugen-return-sends (mugen-send) (newline)))

(defun mugen-newline ()
  "A new line in the message."
  (interactive)
  (newline))

(defun mugen-stop ()
  "Stop mugen's turn (mugen's C-g, /stop)."
  (interactive)
  (mugen--need)
  (mugen--ask "stop")
  (message "mugen: asked to stop"))

(defun mugen-now ()
  "Send mugen the messages waiting now (mugen's C-s, /now)."
  (interactive)
  (mugen--need)
  (mugen--ask "now")
  (message "mugen: sends the waiting messages now"))

(defun mugen-velocity (&optional pick)
  "Go round mugen's speed, the effort staying (mugen's Shift-Tab).
With a prefix argument PICK, pick the speed by name."
  (interactive "P")
  (let* ((conn (mugen--need))
         (st (plist-get conn :state))
         (now (alist-get 'speed st))
         (effort (or (alist-get 'effort st) "?"))
         (to (if pick (completing-read "mugen speed (fast is fast mode): " mugen-speeds nil t) "")))
    (mugen--ask "velocity" :to to)
    (message "mugen: %s %s (was %s %s)"
             effort (if (string-empty-p to) (mugen--next-speed now) to) effort (or now "?"))))

(defun mugen--next-speed (s)
  "The speed after S, round (bend/Emacs.bend em.speed.next)."
  (let ((rest (cdr (member s mugen-speeds))))
    (if rest (car rest) (car mugen-speeds))))

(defun mugen--next-effort (e)
  "The effort after E, round (bend/Emacs.bend em.next)."
  (let ((rest (cdr (member e mugen-efforts))))
    (if rest (car rest) (car mugen-efforts))))

(defun mugen-plan-toggle ()
  "Switch mugen between plan and auto mode (mugen's M-m)."
  (interactive)
  (let* ((conn (mugen--need))
         (cmd (if (alist-get 'plan (plist-get conn :state)) "/auto" "/plan")))
    (mugen--ask "send" :text cmd)
    (message "mugen: %s" cmd)))

(defun mugen-model (model)
  "Switch mugen's model to MODEL, chosen from `mugen-models' (mugen's /model)."
  (interactive
   (let* ((conn (mugen--need))
          (cur (or (alist-get 'model (plist-get conn :state)) "")))
     (list (completing-read (if (string-empty-p cur)
                                "mugen model: "
                              (format "mugen model (now %s): " cur))
                            mugen-models nil nil))))
  (when (string-empty-p (string-trim model)) (user-error "mugen: no model"))
  (mugen-send-string (concat "/model " (string-trim model))))

(defun mugen-compactor (model)
  "Switch mugen's summary model to MODEL (cross-platform, mugen's /compactor)."
  (interactive
   (let* ((conn (mugen--need))
          (cur (or (alist-get 'compactor (plist-get conn :state)) "")))
     (list (completing-read (if (string-empty-p cur)
                                "mugen summary model: "
                              (format "mugen summary model (now %s): " cur))
                            mugen-compactors nil nil))))
  (when (string-empty-p (string-trim model)) (user-error "mugen: no summary model"))
  (mugen-send-string (concat "/compactor " (string-trim model))))

(defun mugen-command (cmd)
  "Send mugen a command CMD (with completion), as if typed."
  (interactive (list (completing-read "mugen command: " mugen-commands nil nil "/")))
  (let ((trimmed (string-trim cmd)))
    (when (string-empty-p trimmed) (user-error "mugen: no command"))
    (cond
     ((equal trimmed "/model") (call-interactively #'mugen-model))
     ((or (equal trimmed "/compactor") (equal trimmed "/summaries"))
      (call-interactively #'mugen-compactor))
     (t (mugen-send-string trimmed)))))

;;;; Emacs mode: this buffer writes mugen's own input

(defun mugen--driven-pid ()
  "The pid of the Emacs that writes mugen's input now (run/emacs/driven), or nil."
  (when-let* ((text (mugen--slurp (mugen--file "run/emacs/driven"))))
    (when (string-match "pid \\([0-9]+\\)" text)
      (string-to-number (match-string 1 text)))))

(defvar-local mugen--driving nil "Whether this Emacs writes mugen's input now.")
(defvar-local mugen--sent-draft nil "The draft mugen last got: (TEXT . AT).")
(defvar-local mugen--draft-timer nil "The draft about to go.")

(defun mugen--draft-now (buf)
  "Send BUF's text and cursor to mugen's input, if it changed and BUF drives."
  (when (buffer-live-p buf)
    (with-current-buffer buf
      (setq mugen--draft-timer nil)
      (let ((d (cons (buffer-string) (1- (point)))))
        (when (and mugen--driving (not (equal d mugen--sent-draft)))
          (setq mugen--sent-draft d)
          (ignore-errors (mugen--ask "draft" :text (car d) :at (cdr d))))))))

(defun mugen--draft-soon ()
  "After a command: the draft goes once Emacs is idle a moment."
  (when (and mugen--driving (not mugen--draft-timer))
    (setq mugen--draft-timer
          (run-with-idle-timer mugen-draft-delay nil #'mugen--draft-now (current-buffer)))))

(defun mugen-emacs-mode-toggle ()
  "Hand mugen's own input to this buffer (emacs mode), or give it back.
While on, mugen's input shows what you write here, as you write it."
  (interactive)
  (mugen--need)
  (setq mugen--driving (not mugen--driving)
        mugen--sent-draft nil)
  (mugen--ask "drive" :on (if mugen--driving t :false) :pid (emacs-pid))
  (when mugen--driving (mugen--draft-now (current-buffer)))
  (message (if mugen--driving
               "mugen: emacs mode on, mugen's input shows this buffer (C-c C-e again, or M-e in mugen, gives it back)"
             "mugen: emacs mode off, mugen's input is its own again")))

;;;; The header and the look at mugen

(defun mugen--header ()
  "The header line: how mugen is."
  (let* ((conn mugen--conn)
         (st (plist-get conn :state)))
    (if (not conn)
        (propertize " mugen: not connected · C-c C-r looks again · C-c ? keys" 'face 'warning)
      (concat
       " " (propertize "無限 mugen" 'face 'mugen-mugen)
       " " (or (alist-get 'version st) "")
       " · " (or (alist-get 'model st) "?")
       " · " (or (alist-get 'effort st) "?")
       (let ((mo (or (alist-get 'model st) ""))
             (sp (or (alist-get 'speed st) "")))
         (if (or (string-empty-p sp) (string-prefix-p "gemini-" mo)) "" (concat " " sp)))
       " · " (if (alist-get 'plan st) (propertize "plan" 'face 'warning) "auto")
       (let ((cp (or (alist-get 'compactor st) "")))
         (if (string-empty-p cp) "" (concat " · summaries on " cp)))
       (if (alist-get 'busy st) (propertize " · works…" 'face 'success) "")
       (let ((n (length (alist-get 'held st)))) (if (> n 0) (format " · %d waiting" n) ""))
       (if mugen--driving (propertize " · ✎ writes mugen's input" 'face 'mugen-you) "")
       (propertize " · C-c C-c sends · C-c ? keys" 'face 'mugen-dim)))))

(defvar mugen--timer nil "The look at mugen, every `mugen-refresh' seconds.")

(defun mugen--buffers ()
  "The live *mugen* buffers."
  (seq-filter (lambda (b) (eq (buffer-local-value 'major-mode b) 'mugen-mode)) (buffer-list)))

(defun mugen--look ()
  "Look at mugen again: its state for each buffer's header, emacs mode, the chat."
  (let ((bufs (mugen--buffers)))
    (if (not bufs)
        (progn (cancel-timer mugen--timer) (setq mugen--timer nil))
      (let ((found (mugen--find))
            (driven (mugen--driven-pid)))
        (dolist (b bufs)
          (with-current-buffer b
            ;; a mugen started anew (another pid) is told Emacs is here
            (when (and (consp found)
                       (not (eql (plist-get found :pid) (plist-get mugen--conn :pid))))
              (ignore-errors (mugen--ask "hello" :pid (emacs-pid))))
            (setq mugen--conn (and (consp found) found))
            (let ((now (and mugen--conn (eql driven (emacs-pid)))))
              (when (and now (not mugen--driving)) (setq mugen--sent-draft nil))
              (setq mugen--driving now)
              ;; (as M-e in mugen began it, or an idle timer never came)
              (when now (mugen--draft-now (current-buffer))))
            (force-mode-line-update)))
        (mugen--chat-refresh)))))

;;;; The chat, as mugen logs it (main/DAY.jsonl), read only

(defun mugen--log-lines (file bytes)
  "FILE's whole lines in its last BYTES bytes."
  (with-temp-buffer
    (let* ((size (file-attribute-size (file-attributes file)))
           (from (max 0 (- size bytes)))
           (coding-system-for-read 'utf-8))
      (insert-file-contents file nil from size)
      (when (> from 0)
        (goto-char (point-min))
        (delete-region (point-min) (min (point-max) (1+ (line-end-position))))))
    (split-string (buffer-string) "\n" t)))

(defun mugen--chat-entries (n)
  "The chat's last N messages: yours, mugen's answers, the reports.
Each is (KIND DATE TEXT)."
  (let ((files (reverse (directory-files (mugen--file "main") t "\\.jsonl\\'")))
        (out nil)
        (tries 0))
    (while (and files (< (length out) n) (< tries 3))
      (let ((got nil))
        (dolist (line (mugen--log-lines (car files) 2000000))
          ;; (a record's first key is its kind: only these are parsed)
          (when (string-match-p "\\`{\"kind\":\"\\(?:user\\|mugen\\|work\\)\"" line)
            (let ((j (ignore-errors (json-parse-string line :object-type 'alist))))
              (when j
                (push (list (alist-get 'kind j) (alist-get 'date j) (alist-get 'text j)) got)))))
        (setq out (append out got)))
      (setq files (cdr files) tries (1+ tries)))
    (reverse (seq-take out n))))

(defun mugen--chat-render (entries)
  "Insert ENTRIES as the chat."
  (dolist (e entries)
    (pcase-let ((`(,kind ,date ,text) e))
      (insert (propertize (pcase kind ("user" "❯ you") ("mugen" "● mugen") (_ "■ report"))
                          'face (if (equal kind "user") 'mugen-you 'mugen-mugen))
              (propertize (concat "  " (if (stringp date) (substring date 0 (min 16 (length date))) ""))
                          'face 'mugen-dim)
              "\n" (or text "") "\n\n"))))

(defvar-local mugen--chat-size nil "The newest log's size when the chat was last shown.")

(defun mugen--chat-fill (&optional follow)
  "Show the chat anew in this buffer; FOLLOW: to its end."
  (let ((inhibit-read-only t)
        (at-end (or follow (eobp))))
    (erase-buffer)
    (if (not (file-directory-p (mugen--file "main")))
        (insert (format "No chat in %s yet.\n" (mugen--where)))
      (mugen--chat-render (mugen--chat-entries mugen-chat-messages)))
    (setq mugen--chat-size (mugen--newest-size))
    (when at-end (goto-char (point-max)))))

(defun mugen--newest-size ()
  "The newest log file's size, or nil."
  (when-let* ((f (car (last (ignore-errors (directory-files (mugen--file "main") t "\\.jsonl\\'"))))))
    (file-attribute-size (file-attributes f))))

(defun mugen--chat-refresh ()
  "The chat buffer anew, if it shows and the log grew."
  (when-let* ((b (get-buffer "*mugen chat*")))
    (when (get-buffer-window b t)
      (with-current-buffer b
        (unless (equal mugen--chat-size (mugen--newest-size))
          (mugen--chat-fill))))))

(define-derived-mode mugen-chat-mode special-mode "mugen chat"
  "mugen's chat, read only: your messages, its answers, the agents' reports.
\\{mugen-chat-mode-map}"
  (setq-local truncate-lines nil)
  (visual-line-mode 1))

(define-key mugen-chat-mode-map (kbd "g") (lambda () (interactive) (mugen--chat-fill t)))
(define-key mugen-chat-mode-map (kbd "n") #'mugen-chat-next)
(define-key mugen-chat-mode-map (kbd "p") #'mugen-chat-previous)

(defun mugen-chat-next ()
  "The chat's next message."
  (interactive)
  (forward-line 1)
  (if (re-search-forward "^\\(❯ you\\|● mugen\\|■ report\\)" nil t)
      (beginning-of-line)
    (goto-char (point-max))))

(defun mugen-chat-previous ()
  "The chat's message before."
  (interactive)
  (re-search-backward "^\\(❯ you\\|● mugen\\|■ report\\)" nil t))

(defun mugen-chat ()
  "Show mugen's chat (its last messages, as it logs them) beside this buffer."
  (interactive)
  (let ((b (get-buffer-create "*mugen chat*")))
    (with-current-buffer b
      (unless (eq major-mode 'mugen-chat-mode) (mugen-chat-mode))
      (mugen--chat-fill t))
    (display-buffer b '(display-buffer-reuse-window (inhibit-same-window . t)))))

;;;; tmux

(defun mugen--tmux-socket (pid)
  "The tmux socket mugen PID runs in (its TMUX), or nil."
  (let ((env (ignore-errors
               (with-temp-buffer
                 (insert-file-contents-literally (format "/proc/%d/environ" pid))
                 (split-string (buffer-string) "\0" t)))))
    (when-let* ((v (seq-find (lambda (e) (string-prefix-p "TMUX=" e)) env)))
      (car (split-string (substring v 5) ",")))))

(defun mugen-jump ()
  "Go to mugen's own screen: its tmux pane made the one its session shows."
  (interactive)
  (let* ((conn (mugen--need))
         (pane (plist-get conn :pane))
         (sock (mugen--tmux-socket (plist-get conn :pid)))
         (args (and sock (list "-S" sock))))
    (if (or (null pane) (string-empty-p pane))
        (user-error "mugen runs outside tmux (pid %d): go to its terminal" (plist-get conn :pid))
      (apply #'call-process mugen-tmux-program nil nil nil
             (append args (list "select-window" "-t" pane ";" "select-pane" "-t" pane)))
      (when (getenv "TMUX")
        (apply #'call-process mugen-tmux-program nil nil nil (append args (list "switch-client" "-t" pane))))
      (let ((where (with-temp-buffer
                     (apply #'call-process mugen-tmux-program nil t nil
                            (append args (list "display-message" "-p" "-t" pane "#{session_name}:#{window_index}")))
                     (string-trim (buffer-string)))))
        (message "mugen: its window %s is the one tmux shows now (from a terminal: tmux attach -t %s)" where where)))))

;;;###autoload
(defun mugen-start ()
  "Start mugen in tmux, detached.
It runs in a new window of the running tmux, or a new session \"mugen\"."
  (interactive)
  (let* ((env (unless (equal (mugen--where) (abbreviate-file-name (expand-file-name "~/.mugen")))
                (list "-e" (concat "MUGEN_DIR=" (expand-file-name mugen-dir)))))
         (server (eq 0 (call-process mugen-tmux-program nil nil nil "has-session")))
         (args (if server
                   (append (list "new-window" "-d" "-n" "mugen") env (list mugen-program))
                 (append (list "new-session" "-d" "-s" "mugen") env (list mugen-program))))
         (rc (apply #'call-process mugen-tmux-program nil nil nil args)))
    (unless (eq rc 0)
      (user-error "mugen: tmux %s failed (%s)" (string-join args " ") rc))
    (message "mugen: started in tmux (%s); waiting for it…" (if server "a new window" "session mugen"))
    (let ((n 0))
      (while (and (stringp (mugen--find)) (< n 50))
        (sit-for 0.2)
        (setq n (1+ n))))
    (mugen)))

;;;; The keys and their manual

;;;; The spellcheck's commands

(declare-function flyspell-buffer "flyspell")
(declare-function ispell-kill-ispell "ispell")
(defvar flyspell-mode)
(defvar ispell-local-dictionary-alist)
(defvar ispell-personal-dictionary)

(defun mugen--spell-program ()
  "The spellcheck's hunspell, if it runs here."
  (or (and (file-name-absolute-p mugen-spell-program)
           (file-executable-p mugen-spell-program)
           mugen-spell-program)
      (executable-find mugen-spell-program)))

(defun mugen--spell-on ()
  "Spellcheck this buffer as mugen does.
Flyspell, with hunspell, its dictionary and your words; when there is no
hunspell, say so (and answer nil)."
  (let ((prog (mugen--spell-program))
        (dict mugen-spell-dictionary))
    (if (not prog)
        (progn (message "mugen: no spellcheck: %s isn't here (`mugen-spell-program')" mugen-spell-program)
               nil)
      (require 'ispell)
      (require 'flyspell)
      (setq-local ispell-program-name prog)
      (setq-local ispell-local-dictionary-alist
                  (list (list dict "[[:alpha:]]" "[^[:alpha:]]" "['’]" nil
                              (list "-d" dict) nil 'utf-8)))
      (setq-local ispell-local-dictionary dict)
      (setq-local ispell-personal-dictionary (expand-file-name mugen-spell-words))
      (flyspell-mode 1)
      t)))

(defun mugen-spell-toggle ()
  "Spellcheck this buffer, or no longer (`flyspell-mode')."
  (interactive)
  (if (bound-and-true-p flyspell-mode)
      (progn (flyspell-mode -1) (message "mugen: spellcheck off"))
    (when (mugen--spell-on) (message "mugen: spellcheck on"))))

(defun mugen-spell-word ()
  "Fix the word at point: hunspell's guesses (mugen's M-s).
There, i adds it to your words."
  (interactive)
  (unless (bound-and-true-p flyspell-mode) (mugen--spell-on))
  (ispell-word))

(defun mugen--spell-form (word)
  "WORD as your words keep it.
Lowercase, unless a capital follows its first letter (GitHub, NASA)."
  (let ((case-fold-search nil))
    (if (string-match-p "\\`.[^[:upper:]]*\\'" word) (downcase word) word)))

(defun mugen-spell-add ()
  "Add the word at point to your words (mugen's M-a).
Then the buffer is checked anew."
  (interactive)
  (let ((word (thing-at-point 'word t)))
    (unless word (user-error "mugen: no word here"))
    (let* ((form (mugen--spell-form word))
           (file (expand-file-name mugen-spell-words))
           (have (and (file-readable-p file)
                      (with-temp-buffer
                        (insert-file-contents file)
                        (member form (split-string (buffer-string) "\n" t))))))
      (if have
          (message "mugen: %s is one of your words already" form)
        (with-temp-buffer
          (when (file-readable-p file) (insert-file-contents file))
          (goto-char (point-max))
          (unless (or (bobp) (eq (char-before) ?\n)) (insert "\n"))
          (insert form "\n")
          (write-region (point-min) (point-max) file nil 'quiet))
        (message "mugen: %s added to your words (%s)" form mugen-spell-words))
      (when (bound-and-true-p flyspell-mode)
        (ispell-kill-ispell t)
        (flyspell-buffer)))))

(defconst mugen--keys
  '(("C-c C-c"   mugen-send              "send the message (mugen's Enter)")
    ("C-<return>" mugen-send             "send it too")
    ("RET"       mugen-return            "a new line (sends with `mugen-return-sends')")
    ("M-RET"     mugen-newline           "a new line, always")
    ("M-p"       mugen-history-previous  "the message sent before (mugen's history)")
    ("M-n"       mugen-history-next      "the one after, then back to your text")
    ("M-r"       mugen-history-search    "pick a message sent before")
    ("C-c C-k"   mugen-stop              "stop mugen's turn (mugen's C-g)")
    ("C-c C-s"   mugen-now               "send the waiting messages now (mugen's C-s)")
    ("<backtab>" mugen-velocity          "the speed, round: slow, fast, the effort staying (mugen's Shift-Tab)")
    ("C-c C-v"   mugen-velocity          "the same; C-u C-c C-v picks the speed by name")
    ("C-c C-p"   mugen-plan-toggle       "plan or auto mode (mugen's M-m)")
    ("C-c C-m"   mugen-model             "choose the model from mugen's list (/model)")
    ("C-c C-u"   mugen-compactor         "choose the summary model cross-platform (/compactor)")
    ("C-c C-e"   mugen-emacs-mode-toggle "emacs mode: mugen's own input shows this buffer (mugen's M-e)")
    ("C-c /"     mugen-command           "a mugen command: /status, /goal …, /model …")
    ("C-c C-l"   mugen-chat              "mugen's chat, read only, beside this buffer")
    ("C-c C-j"   mugen-jump              "go to mugen's own screen (its tmux window)")
    ("C-c C-r"   mugen-reconnect         "look for mugen again (after a restart)")
    ("C-c C-w"   mugen-spell-word        "fix the word at point: hunspell's guesses, i adds it to your words (mugen's M-s)")
    ("C-c C-a"   mugen-spell-add         "add the word at point to your words (mugen's M-a)")
    ("C-c C-t"   mugen-spell-toggle      "the spellcheck on or off (flyspell; mugen's /spell)")
    ("C-c C-q"   mugen-quit              "close this buffer (mugen goes on)")
    ("C-c ?"     mugen-keys              "this list"))
  "The keys of `mugen-mode': key, command, what it does.")

(defvar mugen-mode-map
  (let ((map (make-sparse-keymap)))
    (dolist (k mugen--keys)
      (define-key map (kbd (car k)) (cadr k)))
    map)
  "The keys of `mugen-mode' (see `mugen--keys').")

(defun mugen--manual ()
  "The keys, as a short manual."
  (concat
   "mugen in Emacs: write here, send, and mugen takes it as typed in its own input.\n"
   "Its own input keeps working; both at once.\n\n"
   (mapconcat (lambda (k) (format "  %-11s %s" (car k) (nth 2 k))) mugen--keys "\n")
   "\n\nIn *mugen chat* (C-c C-l): n and p go from message to message, g reads it anew, q closes.\n"
   "In mugen itself: Shift-Tab the speed, M-m plan or auto, M-e gives Emacs the input (or takes it back).\n"
   "The header line says how mugen is: version, model, effort and speed, mode, whether it works.\n"
   "Your spelling is checked as you write (flyspell, as mugen's own: hunspell en_US and your words,\n"
   "~/.hunspell_en_US): a red word, C-c C-w fixes it, C-c C-a adds it; flyspell's C-. and C-, work too.\n"
   "If no mugen runs, M-x mugen says why; s there (or M-x mugen-start) starts one in tmux.\n"
   "Manual: docs/emacs.md in mugen's source (~/src/mugen/docs/emacs.md).\n"))

(defun mugen-keys ()
  "Show the keys of `mugen-mode', a short manual."
  (interactive)
  (with-help-window "*mugen keys*"
    (princ (mugen--manual))))

(defun mugen-reconnect ()
  "Look for mugen again, and say hello to it."
  (interactive)
  (let ((found (mugen--find)))
    (if (stringp found)
        (progn (setq mugen--conn nil) (force-mode-line-update)
               (user-error "mugen: %s" found))
      (setq mugen--conn found)
      (mugen--ask "hello" :pid (emacs-pid))
      (force-mode-line-update)
      (message "mugen: connected to pid %d" (plist-get found :pid)))))

(defun mugen-quit ()
  "Close this buffer; mugen goes on."
  (interactive)
  (kill-buffer (current-buffer)))

(defun mugen--bye ()
  "This buffer goes: mugen's input given back, and a bye."
  (when (eq major-mode 'mugen-mode)
    (ignore-errors
      (when (consp (mugen--find))
        (when mugen--driving (mugen--ask "drive" :on :false :pid (emacs-pid)))
        (mugen--ask "bye" :pid (emacs-pid))))))

(defun mugen--bye-all ()
  "Emacs leaves: every *mugen* buffer says bye."
  (dolist (b (mugen--buffers))
    (with-current-buffer b (mugen--bye))))

(define-derived-mode mugen-mode text-mode "mugen"
  "Write messages to the running mugen; C-c ? lists the keys.

\\{mugen-mode-map}"
  (setq-local header-line-format '(:eval (mugen--header)))
  (add-hook 'post-command-hook #'mugen--draft-soon nil t)
  (add-hook 'kill-buffer-hook #'mugen--bye nil t)
  (add-hook 'kill-emacs-hook #'mugen--bye-all)
  (when mugen-spell (mugen--spell-on))
  (unless mugen--timer
    (setq mugen--timer (run-with-timer mugen-refresh mugen-refresh #'mugen--look))))

;;;; Not running

(defvar mugen-why-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "g") #'mugen)
    (define-key map (kbd "s") #'mugen-start)
    map)
  "The keys of *mugen: not running*.")

(define-derived-mode mugen-why-mode special-mode "mugen?"
  "Why no mugen runs, and what to do: g looks again, s starts one, q closes.")

(defun mugen--why-buffer (why)
  "Show WHY no mugen runs, and what to do."
  (with-current-buffer (get-buffer-create "*mugen: not running*")
    (mugen-why-mode)
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert (propertize "No mugen to write to.\n\n" 'face 'warning)
              "Why: " why ".\n\n"
              "What to do:\n"
              "  • Start mugen in a terminal, in tmux (where Emacs and mugen-web find it):\n"
              "        tmux new -A -s main\n"
              "        mugen\n"
              "    or press s here: Emacs starts it in a new tmux window, detached.\n"
              "  • The first time on this machine: sign Claude Code in once, with mugen login.\n"
              "  • mugen runs but is older than 0.24.0: update it (!ns in mugen), then /restart there.\n"
              (format "  • Another chat? M-x customize-option RET mugen-dir (now %s), or MUGEN_DIR.\n\n" (mugen--where))
              "Keys: g looks again · s starts mugen in tmux · q closes")
      (goto-char (point-min)))
    (pop-to-buffer (current-buffer))))

;;;###autoload
(defun mugen ()
  "Write to the running mugen: the buffer *mugen*, beside mugen's own input.
If no mugen runs, say why and what to do."
  (interactive)
  (let ((found (mugen--find)))
    (if (stringp found)
        (progn (mugen--why-buffer found)
               (message "mugen: %s" found))
      (when-let* ((w (get-buffer "*mugen: not running*"))) (kill-buffer w))
      (with-current-buffer (get-buffer-create "*mugen*")
        (unless (eq major-mode 'mugen-mode) (mugen-mode))
        (setq mugen--conn found)
        (mugen--ask "hello" :pid (emacs-pid))
        (pop-to-buffer (current-buffer))
        (message "mugen: connected (pid %d) · C-c C-c sends · C-c ? keys" (plist-get found :pid))))))

(provide 'mugen)
;;; mugen.el ends here
