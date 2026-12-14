;;; mugen-tests.el --- Tests of mugen.el  -*- lexical-binding: t; -*-

;;; Commentary:

;; ERT, in batch: emacs -Q --batch -L emacs -l mugen-tests -f
;; ert-run-tests-batch-and-exit (the flake check `elisp').  Each test has a
;; data dir of its own, and a stand-in mugen where one must run: a script
;; named mugen, so its process's name is mugen, as the real one's is.  The
;; real mugen reading these asks is the scenario `emacs'.

;;; Code:

(require 'ert)
(require 'mugen)

;; (the spellcheck is tested on its own, below: elsewhere no hunspell starts)
(setq mugen-spell nil)

(defvar mugen-test--procs nil "The stand-ins started.")

(defmacro mugen-test--with-dir (&rest body)
  "Run BODY with `mugen-dir' a fresh dir, everything it made gone after."
  (declare (indent 0))
  `(let ((mugen-dir (make-temp-file "mugen-test-" t))
         (mugen-refresh 3600))
     (unwind-protect (progn ,@body)
       (dolist (b (append (mugen--buffers)
                          (delq nil (list (get-buffer "*mugen: not running*")
                                          (get-buffer "*mugen chat*")))))
         (with-current-buffer b (setq-local kill-buffer-hook nil))
         (kill-buffer b))
       (when mugen--timer (cancel-timer mugen--timer) (setq mugen--timer nil))
       (dolist (p mugen-test--procs) (ignore-errors (delete-process p)))
       (setq mugen-test--procs nil)
       (delete-directory mugen-dir t))))

(defun mugen-test--put (file text)
  "Write TEXT to FILE under `mugen-dir'."
  (let ((path (mugen--file file)))
    (make-directory (file-name-directory path) t)
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region text nil path nil 'silent))))

(defun mugen-test--fake ()
  "A live process named mugen (a script that sleeps): its pid."
  (let ((script (expand-file-name "bin/mugen" mugen-dir)))
    (make-directory (file-name-directory script) t)
    (with-temp-file script
      (insert "#!" (executable-find "sh") "\nsleep 60\n"))
    (set-file-modes script #o755)
    (let ((p (start-process "fake-mugen" nil script)))
      (push p mugen-test--procs)
      (sleep-for 0.2)
      (process-id p))))

(defun mugen-test--dead-pid ()
  "The pid of a process that has ended."
  (let ((p (start-process "gone" nil (executable-find "sh") "-c" "exit 0")))
    (while (process-live-p p) (sleep-for 0.05))
    (process-id p)))

(defun mugen-test--running (&optional state)
  "A stand-in mugen running for `mugen-dir', its state STATE (JSON text)."
  (let ((pid (mugen-test--fake)))
    (mugen-test--put "lock" (format "pid %d\npane %%9\n" pid))
    (mugen-test--put "run/state.json"
                     (or state "{\"plan\":false,\"model\":\"opus-5.5\",\"effort\":\"xhigh\",\"speed\":\"fast\",\"busy\":true,\"held\":[\"one\"],\"version\":\"0.24.0\",\"emacs\":1}\n"))
    (make-directory (mugen--file "run/emacs/in") t)
    pid))

(defun mugen-test--asks ()
  "The asks written, oldest first, each an alist."
  (mapcar (lambda (f)
            (json-parse-string (mugen--slurp f) :object-type 'alist :false-object :false))
          (directory-files (mugen--file "run/emacs/in") t "\\`[^.].*\\.json\\'")))

(defun mugen-test--half-written ()
  "Ask files left half-written (.NAME.json)."
  (directory-files (mugen--file "run/emacs/in") nil "\\`\\.[^.]" t))

;;;; Finding mugen

(ert-deftest mugen-test-no-dir ()
  (let ((mugen-dir "/nonexistent/mugen-test"))
    (should (string-match-p "does not exist" (mugen--find)))))

(ert-deftest mugen-test-no-lock ()
  (mugen-test--with-dir
    (should (string-match-p "lock is missing" (mugen--find)))))

(ert-deftest mugen-test-gone ()
  (mugen-test--with-dir
    (let ((pid (mugen-test--dead-pid)))
      (mugen-test--put "lock" (format "pid %d\npane %%3\n" pid))
      (should (string-match-p (format "names mugen %d, which is gone" pid) (mugen--find))))))

(ert-deftest mugen-test-not-mugen ()
  "A lock whose pid is some other live process (this Emacs) is no mugen."
  (mugen-test--with-dir
    (mugen-test--put "lock" (format "pid %d\npane %%3\n" (emacs-pid)))
    (should (string-match-p "which is gone" (mugen--find)))))

(ert-deftest mugen-test-too-old ()
  (mugen-test--with-dir
    (let ((pid (mugen-test--fake)))
      (mugen-test--put "lock" (format "pid %d\npane %%9\n" pid))
      (mugen-test--put "run/state.json" "{\"model\":\"opus-5.5\",\"version\":\"0.23.0\"}\n")
      (let ((why (mugen--find)))
        (should (stringp why))
        (should (string-match-p "mugen 0.23.0 runs" why))
        (should (string-match-p "needs mugen 0.24.0 or later" why))))))

(ert-deftest mugen-test-found ()
  (mugen-test--with-dir
    (let* ((pid (mugen-test--running))
           (found (mugen--find)))
      (should (consp found))
      (should (eql (plist-get found :pid) pid))
      (should (equal (plist-get found :pane) "%9"))
      (should (equal (alist-get 'effort (plist-get found :state)) "xhigh")))))

(ert-deftest mugen-test-not-running-says-what-to-do ()
  (mugen-test--with-dir
    (mugen)
    (should-not (get-buffer "*mugen*"))
    (with-current-buffer "*mugen: not running*"
      (should (eq major-mode 'mugen-why-mode))
      (let ((text (buffer-string)))
        (should (string-match-p "lock is missing" text))
        (should (string-match-p "tmux new -A -s main" text))
        (should (string-match-p "mugen login" text))
        (should (string-match-p "press s here" text))
        (should (string-match-p "0\\.24\\.0" text)))
      (should (eq (key-binding (kbd "g")) #'mugen))
      (should (eq (key-binding (kbd "s")) #'mugen-start)))
    ;; and special-mode's own keys are left as they were
    (should-not (eq (lookup-key special-mode-map (kbd "s")) #'mugen-start))))

;;;; Asking

(ert-deftest mugen-test-connect-and-send ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen)
    (with-current-buffer "*mugen*"
      (should (eq major-mode 'mugen-mode))
      (should (equal (mugen-test--asks) `(((do . "hello") (pid . ,(emacs-pid))))))
      (insert "hola\nmundo \"á\"\n\n")
      (mugen-send)
      (should (equal (buffer-string) ""))
      (should (equal (cdr (mugen-test--asks))
                     '(((do . "send") (text . "hola\nmundo \"á\"")))))
      (should-not (mugen-test--half-written))
      (should-error (mugen-send) :type 'user-error))))

(ert-deftest mugen-test-send-string ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen-send-string "from elisp")
    (mugen-send-string "and again")
    (should (equal (mapcar (lambda (a) (alist-get 'text a)) (mugen-test--asks))
                   '("from elisp" "and again")))))

(ert-deftest mugen-test-send-when-gone ()
  (mugen-test--with-dir
    (mugen-test--put "lock" (format "pid %d\n" (mugen-test--dead-pid)))
    (should-error (mugen-send-string "lost?") :type 'user-error)))

(ert-deftest mugen-test-keys-ask ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen)
    (with-current-buffer "*mugen*"
      (mugen-stop)
      (mugen-now)
      (mugen-velocity)
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "fast")))
        (mugen-velocity t))
      (mugen-plan-toggle)
      (mugen-command "/status ")
      (should (equal (cdr (mugen-test--asks))
                     '(((do . "stop")) ((do . "now"))
                       ((do . "velocity") (to . "")) ((do . "velocity") (to . "fast"))
                       ((do . "send") (text . "/plan")) ((do . "send") (text . "/status"))))))))

(ert-deftest mugen-test-next-speed ()
  (should (equal (mapcar #'mugen--next-speed '("slow" "fast" "turbo" nil))
                 '("fast" "slow" "slow" "slow"))))

(ert-deftest mugen-test-next-effort ()
  (should (equal (mapcar #'mugen--next-effort '("low" "medium" "high" "xhigh" "max" "turbo" nil))
                 '("medium" "high" "xhigh" "max" "low" "low" "low"))))

;;;; Emacs mode

(ert-deftest mugen-test-emacs-mode ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen)
    (with-current-buffer "*mugen*"
      (insert "draft")
      (mugen--draft-now (current-buffer))
      ;; not driving: no draft goes
      (should (equal (length (mugen-test--asks)) 1))
      (mugen-emacs-mode-toggle)
      (should mugen--driving)
      (should (equal (cdr (mugen-test--asks))
                     `(((do . "drive") (on . t) (pid . ,(emacs-pid)))
                       ((do . "draft") (text . "draft") (at . 5)))))
      ;; the same text and cursor again: nothing more
      (mugen--draft-now (current-buffer))
      (should (equal (length (mugen-test--asks)) 3))
      (goto-char 3)
      (mugen--draft-now (current-buffer))
      (should (equal (car (last (mugen-test--asks))) '((do . "draft") (text . "draft") (at . 2))))
      (mugen-emacs-mode-toggle)
      (should-not mugen--driving)
      (should (equal (car (last (mugen-test--asks)))
                     `((do . "drive") (on . :false) (pid . ,(emacs-pid))))))))

(ert-deftest mugen-test-driven-by-mugen ()
  "M-e in mugen (run/emacs/driven names this Emacs): the next look drives."
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen)
    (with-current-buffer "*mugen*"
      (should-not mugen--driving)
      (mugen-test--put "run/emacs/driven" (format "pid %d\n" (emacs-pid)))
      (mugen--look)
      (should mugen--driving)
      (should (string-match-p "writes mugen's input" (mugen--header)))
      (delete-file (mugen--file "run/emacs/driven"))
      (mugen--look)
      (should-not mugen--driving))))

(ert-deftest mugen-test-bye ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen)
    (with-current-buffer "*mugen*" (mugen-emacs-mode-toggle))
    (kill-buffer "*mugen*")
    (let ((asks (mugen-test--asks)))
      (should (equal (seq-take (reverse asks) 2)
                     `(((do . "bye") (pid . ,(emacs-pid)))
                       ((do . "drive") (on . :false) (pid . ,(emacs-pid)))))))))

;;;; The header, the history, the chat

(ert-deftest mugen-test-header ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen)
    (with-current-buffer "*mugen*"
      (let ((h (substring-no-properties (mugen--header))))
        (should (string-match-p "0\\.24\\.0 · opus-5\\.5 · xhigh fast · auto · works… · 1 waiting" h))
        (should (string-match-p (regexp-quote "C-c ? keys") h))))
    (with-temp-buffer
      (setq mugen--conn nil)
      (should (string-match-p "not connected" (mugen--header))))))

(ert-deftest mugen-test-history ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen-test--put "history" "first\n\"two\\nlines\"\nthird\nfirst\n")
    (should (equal (mugen--history-read) '("first" "third" "two\nlines")))
    (mugen)
    (with-current-buffer "*mugen*"
      (insert "mine")
      (mugen-history-previous 1)
      (should (equal (buffer-string) "first"))
      (mugen-history-previous 1)
      (should (equal (buffer-string) "third"))
      (mugen-history-previous 1)
      (should (equal (buffer-string) "two\nlines"))
      (mugen-history-previous 1)
      (should (equal (buffer-string) "two\nlines"))
      (mugen-history-next 1)
      (mugen-history-next 1)
      (should (equal (buffer-string) "first"))
      (mugen-history-next 1)
      (should (equal (buffer-string) "mine")))))

(ert-deftest mugen-test-chat ()
  (mugen-test--with-dir
    (mugen-test--put "main/2026-11-21.jsonl"
                     "{\"kind\":\"user\",\"text\":\"older\",\"i\":0,\"date\":\"2026-11-21T10:00:00.000Z\"}\n")
    (mugen-test--put "main/2026-11-22.jsonl"
                     (concat "{\"kind\":\"user\",\"text\":\"hi mugen\",\"i\":1,\"date\":\"2026-11-22T10:00:00.000Z\"}\n"
                             "{\"kind\":\"tool\",\"text\":\"shell {}\",\"i\":2,\"date\":\"2026-11-22T10:00:01.000Z\"}\n"
                             "{\"kind\":\"echo\",\"text\":\"ok\",\"i\":3,\"date\":\"2026-11-22T10:00:02.000Z\"}\n"
                             "{\"kind\":\"mugen\",\"text\":\"Hello **there**.\",\"i\":4,\"date\":\"2026-11-22T10:00:03.000Z\"}\n"
                             "{\"kind\":\"work\",\"text\":\"[Agent] done\",\"i\":5,\"date\":\"2026-11-22T10:00:04.000Z\"}\n"))
    (should (equal (mapcar #'car (mugen--chat-entries 10)) '("user" "user" "mugen" "work")))
    (should (equal (mapcar #'car (mugen--chat-entries 2)) '("mugen" "work")))
    (mugen-chat)
    (with-current-buffer "*mugen chat*"
      (let ((text (buffer-string)))
        (should (string-match-p "❯ you  2026-11-22T10:00\nhi mugen" text))
        (should (string-match-p "● mugen  2026-11-22T10:00\nHello \\*\\*there\\*\\*." text))
        (should (string-match-p "\\[Agent\\] done" text))
        (should-not (string-match-p "shell {}" text))))))

;;;; The keys and their manual

(ert-deftest mugen-test-keys-and-manual ()
  (let ((manual (mugen--manual)))
    (dolist (k mugen--keys)
      (should (eq (lookup-key mugen-mode-map (kbd (car k))) (cadr k)))
      (should (commandp (cadr k)))
      (should (string-match-p (regexp-quote (car k)) manual)))
    ;; every command the map binds is in the list (so in the manual)
    (let ((cmds nil))
      (cl-labels ((walk (map)
                    (map-keymap-internal (lambda (_ev b)
                                           (if (keymapp b) (walk b) (push b cmds)))
                                         map)))
        (walk mugen-mode-map))
      (should cmds)
      (dolist (c cmds)
        (should (seq-find (lambda (k) (eq (cadr k) c)) mugen--keys))))
    (should (string-match-p "docs/emacs.md" manual))))

(ert-deftest mugen-test-return ()
  (mugen-test--with-dir
    (mugen-test--running)
    (mugen)
    (with-current-buffer "*mugen*"
      (insert "a")
      (mugen-return)
      (should (equal (buffer-string) "a\n"))
      (let ((mugen-return-sends t))
        (mugen-return))
      (should (equal (buffer-string) ""))
      (should (equal (car (last (mugen-test--asks))) '((do . "send") (text . "a")))))))

;;;; The spellcheck

(ert-deftest mugen-test-spell-form ()
  ;; as mugen's Spell.bend keeps a word: lowercase, unless a capital follows
  ;; its first letter
  (should (equal (mugen--spell-form "Hello") "hello"))
  (should (equal (mugen--spell-form "bend") "bend"))
  (should (equal (mugen--spell-form "GitHub") "GitHub"))
  (should (equal (mugen--spell-form "NASA") "NASA")))

(ert-deftest mugen-test-spell-add ()
  ;; the word at point goes to your words once, a line of its own
  (let* ((dir (make-temp-file "mugen-spell-" t))
         (mugen-spell-words (expand-file-name "words" dir)))
    (with-temp-file mugen-spell-words (insert "telomare"))
    (with-temp-buffer
      (insert "Hhefesto wrote")
      (goto-char (point-min))
      (mugen-spell-add)
      (mugen-spell-add))
    (should (equal (with-temp-buffer (insert-file-contents mugen-spell-words) (buffer-string))
                   "telomare\nhhefesto\n"))
    (delete-directory dir t)))

(ert-deftest mugen-test-spell-none ()
  ;; no hunspell: no flyspell, and the buffer works on
  (let ((mugen-spell-program "/nonexistent/hunspell"))
    (with-temp-buffer
      (should-not (mugen--spell-on))
      (should-not (bound-and-true-p flyspell-mode)))))

(ert-deftest mugen-test-spell-on ()
  ;; with hunspell: flyspell, on mugen's dictionary and your words
  (skip-unless (executable-find "hunspell"))
  (let ((mugen-spell-program "hunspell")
        (mugen-spell-words "~/.hunspell_en_US"))
    (with-temp-buffer
      (should (mugen--spell-on))
      (should flyspell-mode)
      (should (equal ispell-local-dictionary "en_US"))
      (should (equal ispell-personal-dictionary (expand-file-name "~/.hunspell_en_US")))
      (flyspell-mode -1))))

(ert-deftest mugen-test-model ()
  ;; C-c C-m / mugen-model (and /model via mugen-command) picks from mugen-models; Gemini headers omit slow
  (mugen-test--with-dir
    (mugen-test--running "{\"plan\":false,\"model\":\"gemini-4-carbon\",\"effort\":\"high\",\"speed\":\"slow\",\"busy\":false,\"held\":[],\"version\":\"0.31.0\",\"emacs\":1}\n")
    (mugen)
    (with-current-buffer "*mugen*"
      (should (string-match-p "gemini-4-carbon · high · auto" (mugen--header)))
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "gemini-4-neon")))
        (mugen-command "/model"))
      (should (equal (car (last (mugen-test--asks)))
                     '((do . "send") (text . "/model gemini-4-neon")))))))

(ert-deftest mugen-test-compactor ()
  ;; C-c C-u / mugen-compactor (and /compactor via mugen-command) picks from mugen-compactors; header shows summaries
  (mugen-test--with-dir
    (mugen-test--running "{\"plan\":false,\"model\":\"gemini-4-neon\",\"effort\":\"xhigh\",\"speed\":\"slow\",\"compactor\":\"gpt-6-luna\",\"busy\":false,\"held\":[],\"version\":\"0.45.0\",\"emacs\":1}\n")
    (mugen)
    (with-current-buffer "*mugen*"
      (should (string-match-p "summaries on gpt-6-luna" (mugen--header)))
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "gemini-2.5-flash-lite")))
        (mugen-command "/compactor"))
      (should (equal (car (last (mugen-test--asks)))
                     '((do . "send") (text . "/compactor gemini-2.5-flash-lite")))))))

(provide 'mugen-tests)
;;; mugen-tests.el ends here
