;;; init-agent.el --- Python editing -*- lexical-binding: t -*-
;;; Commentary:
;;; Code:

;;; Requires agent installation before usage https://github.com/xenodium/agent-shell

(require-package 'agent-shell)
(use-package agent-shell
  :ensure t
  :config
  (setq agent-shell-anthropic-claude-environment
        (agent-shell-make-environment-variables :inherit-env t)))

(require-package 'agent-recall)
(require 'agent-recall)
(use-package agent-recall
  :ensure t
  :config
  (setq agent-recall-search-paths '("~/.emacs.d/.agent-shell")))

(defun local/agent-shell-dot-subdir (subdir)
  "Sets a common agent shell directory for later usage in agent-recall."
  (let* ((cwd (string-remove-suffix "/" (agent-shell-cwd)))
         (sanitized (replace-regexp-in-string "/" "-" (string-remove-prefix "/" cwd))))
    (expand-file-name subdir (locate-user-emacs-file (concat ".agent-shell/" sanitized)))))


(setopt agent-shell-dot-subdir-function #'local/agent-shell-dot-subdir)


;; Use litarary programming with LLMs
(require-package 'ob-agent-shell)
(require 'ob-agent-shell)
(use-package ob-agent-shell
  :ensure t
  :after (agent-shell org)
  :config
  (add-to-list 'org-babel-load-languages '(agent-shell . t))
  (org-babel-do-load-languages 'org-babel-load-languages
                               org-babel-load-languages)
  ;; Avoid org fontification error for agent-shell blocks
  (add-to-list 'org-src-lang-modes '("agent-shell" . text)))

;;; Manually installed through adding a git repository.
(require 'agent-review)

;; (use-package agent-shell-workspace
;;   :vc (:url "https://github.com/gveres/agent-shell-workspace")
;;   :ensure t
;;   :after agent-shell
;;   :bind (:map agent-shell-mode-map ("C-q" . agent-shell-workspace-toggle)))

;; Ensure ~/.local/bin is on PATH and exec-path (for user-local tools like mmdc)
(let ((local-bin (expand-file-name "~/.local/bin")))
  (add-to-list 'exec-path local-bin)
  (unless (member local-bin (split-string (or (getenv "PATH") "") path-separator))
    (setenv "PATH" (concat local-bin path-separator (or (getenv "PATH") "")))))

(defun local/ensure-nerd-icons-fonts ()
  "Install `nerd-icons' fonts automatically if missing on macOS or Linux."
  (interactive)
  (unless noninteractive
    (let* ((font-dir (cond
                      (*is-a-mac*
                       (expand-file-name "Library/Fonts" (getenv "HOME")))
                      ((eq system-type 'gnu/linux)
                       (expand-file-name
                        "fonts"
                        (or (getenv "XDG_DATA_HOME")
                            (expand-file-name ".local/share" (getenv "HOME")))))))
           (subdir (and (boundp 'nerd-icons-fonts-subdirectory)
                        nerd-icons-fonts-subdirectory))
           (dest (if (and font-dir subdir)
                     (expand-file-name subdir font-dir)
                   font-dir))
           (font-names (if (boundp 'nerd-icons-font-names)
                           nerd-icons-font-names
                         '("NFM.ttf"))))
      (when (and dest
                 (not (seq-every-p (lambda (f)
                                     (file-exists-p (expand-file-name f dest)))
                                   font-names)))
        (condition-case err
            (nerd-icons-install-fonts t)
          (error
           (message "agent-ui: failed to auto-install nerd-icons fonts: %S" err)))))))

(defun local/ensure-mermaid-cli ()
  "Install Mermaid CLI (`mmdc') asynchronously if missing on macOS or Linux."
  (interactive)
  (unless (or noninteractive (executable-find "mmdc"))
    (let* ((prefix (expand-file-name "~/.local"))
           (puppeteer (expand-file-name
                       "lib/node_modules/@mermaid-js/mermaid-cli/node_modules/.bin/puppeteer"
                       prefix))
           (npm-cmd (format "npm install -g --prefix %s @mermaid-js/mermaid-cli && %s browsers install chrome-headless-shell"
                            (shell-quote-argument prefix)
                            (shell-quote-argument puppeteer)))
           (cmd (cond
                 (*is-a-mac*
                  (cond
                   ((executable-find "npm") npm-cmd)
                   ((executable-find "brew")
                    (concat "eval \"$(brew shellenv)\" && brew install node && " npm-cmd))
                   (t
                    (message "agent-ui: install Homebrew or Node.js to auto-install mermaid-cli (mmdc)")
                    nil)))
                 ((eq system-type 'gnu/linux)
                  (if (executable-find "npm")
                      npm-cmd
                    (message "agent-ui: npm not found; install nodejs/npm (e.g. 'sudo pacman -S nodejs npm' on CachyOS) to auto-install mermaid-cli (mmdc)")
                    nil)))))
      (when cmd
        (message "agent-ui: installing mermaid-cli (mmdc) in background (see *agent-ui-install*)...")
        (make-process
         :name "agent-ui-install-mmdc"
         :buffer "*agent-ui-install*"
         :command (list (or (executable-find "bash") shell-file-name) "-c" cmd)
         :sentinel (lambda (proc event)
                     (when (memq (process-status proc) '(exit signal))
                       (if (= (process-exit-status proc) 0)
                           (message "agent-ui: mermaid-cli (mmdc) installed successfully")
                         (message "agent-ui: mermaid-cli install failed (%s); see *agent-ui-install*"
                                  (string-trim event))))))))))

;; Visual canvas for coding agents (https://github.com/smyrgeorge/agent-ui)
(require-package 'nerd-icons)
(use-package nerd-icons
  :config
  (add-hook 'after-init-hook #'local/ensure-nerd-icons-fonts))

(require-package 'vui)
(use-package agent-ui
  :vc (:url "https://github.com/smyrgeorge/agent-ui" :rev :newest)
  :after agent-shell
  :config
  (require 'server)
  (unless (server-running-p)
    (server-start))
  (agent-ui-mode 1)
  (add-hook 'after-init-hook #'local/ensure-mermaid-cli))

;; Dashboard / landing page for agent-shell (https://github.com/wandersoncferreira/agent-shell-dashboard)
(defun local/agent-shell-dashboard-transcript-dirs (dirs)
  "Include centralized transcript dirs from `local/agent-shell-dot-subdir' in DIRS."
  (let* ((base (locate-user-emacs-file ".agent-shell"))
         (central (when (file-directory-p base)
                    (seq-filter #'file-directory-p
                                (cons (expand-file-name "transcripts/" base)
                                      (mapcar (lambda (d) (expand-file-name "transcripts/" d))
                                              (directory-files base t "\\`[^.]")))))))
    (delete-dups (append dirs central))))

;; agent-shell now writes transcript headers as YAML frontmatter.  The dashboard
;; only reads the old "**Session ID:** value" lines, so it skips new sessions.
(defun local/agent-shell-dashboard-header-field (orig name)
  "Return header field NAME from YAML frontmatter, or call ORIG without one.
\"Session ID\" maps to the key `session_id'."
  (save-excursion
    (goto-char (point-min))
    (if (not (looking-at "---\n"))
        (funcall orig name)
      (forward-line 1)
      (let ((end (save-excursion (re-search-forward "^---$" nil t)))
            (key (string-replace " " "_" (downcase name))))
        (when (re-search-forward (format "^%s: *\\(.+\\)$" (regexp-quote key)) end t)
          (let ((value (string-trim (match-string 1))))
            (if (string-prefix-p "\"" value)
                (json-parse-string value)
              value)))))))

(defun local/agent-shell-dashboard-first-prompt (session)
  "Return the first user prompt of SESSION on one line, or nil if none."
  (when-let* ((file (plist-get session :file))
              ((file-readable-p file)))
    (with-temp-buffer
      (insert-file-contents file nil 0 8192)
      (goto-char (point-min))
      (when (re-search-forward "^## User\\b.*\n" nil t)
        (let* ((start (point))
               (end (if (re-search-forward "^## " nil t)
                        (match-beginning 0)
                      (point-max)))
               (prompt (string-join
                        (split-string (buffer-substring-no-properties start end))
                        " ")))
          (unless (string-empty-p prompt)
            prompt))))))

(defvar local/agent-shell-dashboard-titles (make-hash-table :test 'equal)
  "Session titles by session id, as (FILE-TIME . TITLE).")

(defun local/agent-shell-dashboard-title (session)
  "Return the title that the agent saved for SESSION, or nil.
Transcripts do not record titles.  Claude saves them in its session file,
and Codex saves them in one index file."
  (when-let* ((id (plist-get session :id))
              (file (if (equal (plist-get session :agent) "Codex")
                        (expand-file-name "~/.codex/session_index.jsonl")
                      (car (file-expand-wildcards
                            (format "~/.claude/projects/*/%s.jsonl" id) t))))
              (time (file-attribute-modification-time (file-attributes file))))
    (let ((cached (gethash id local/agent-shell-dashboard-titles)))
      (if (equal (car cached) time)
          (cdr cached)
        (let (title custom)
          ;; The last title wins, but a title set by the user beats all others.
          (dolist (line (process-lines-ignore-status
                         "grep" "-E"
                         (format "^\\{\"(type\":\"(ai|custom)-title|id\":\"%s)\"" id)
                         (expand-file-name file)))
            (when-let* ((entry (ignore-errors
                                 (json-parse-string line :object-type 'alist))))
              (setq title (or (alist-get 'aiTitle entry)
                              (alist-get 'thread_name entry)
                              title)
                    custom (or (alist-get 'customTitle entry) custom))))
          (setq title (or custom title))
          (puthash id (cons time title) local/agent-shell-dashboard-titles)
          title)))))

(defun local/agent-shell-dashboard-session-name (session)
  "Return a name for closed SESSION in the style of a live buffer name.
For example \"Claude @ project: title\".  Without a title, use the first prompt."
  (let ((about (or (local/agent-shell-dashboard-title session)
                   (local/agent-shell-dashboard-first-prompt session))))
    (propertize (concat (plist-get session :agent) " @ "
                        (file-name-nondirectory
                         (directory-file-name (plist-get session :cwd)))
                        (and about (concat ": " about)))
                'local/closed-session t)))

;; The package cuts session names to 18 characters.  Show them in full instead.
(require 'cl-lib)
(defun local/agent-shell-dashboard-full-names (render &rest args)
  "Call RENDER with ARGS, showing complete session names.
Move the columns after the name to the right to fit the longest name.
Names of recent sessions fill the space before their path column."
  (let* ((names (mapcar #'agent-shell-dashboard--clean-name
                        (agent-shell-dashboard--buffers)))
         (columns '(agent-shell-dashboard--col-path
                    agent-shell-dashboard--col-model
                    agent-shell-dashboard--col-time))
         (needed (+ agent-shell-dashboard--col-name 2
                    (apply #'max 0 (mapcar #'string-width names))))
         (shift (max 0 (- needed agent-shell-dashboard--col-path)))
         (fit (symbol-function 'agent-shell-dashboard--fit)))
    (cl-progv columns (mapcar (lambda (c) (+ shift (symbol-value c))) columns)
      (cl-letf (((symbol-function 'agent-shell-dashboard--fit)
                 (lambda (str width)
                   (cond
                    ((member str names) str)
                    ;; The name starts at column 4; keep 2 columns as a gap.
                    ((and (> (length str) 0)
                          (get-text-property 0 'local/closed-session str))
                     (funcall fit str (- agent-shell-dashboard--col-model 6)))
                    (t (funcall fit str width))))))
        (apply render args)))))

;; When does a session need the user?  The package only looks at permission
;; requests and at output that was not on screen.  Add these rules:
;; - A question needs the user until they answer it or dismiss it with `d'.
;; - A failed session needs the user.
;; - Output counts as seen only if Emacs has the focus.
(defvar local/agent-attention-messages (make-hash-table :test 'eq :weakness 'key)
  "Shell buffer -> (FILE-TIME TEXT FINAL-P), the last agent message.")

(defvar local/agent-attention-dismissed (make-hash-table :test 'eq :weakness 'key)
  "Shell buffer -> the last agent message that the user dismissed.")

(defun local/agent-attention-read-message (file)
  "Return (TEXT FINAL-P) for the last agent message in the transcript FILE.
FINAL-P is non-nil if nothing follows it: no tool call and no user prompt.
Headings inside the message do not end it."
  (with-temp-buffer
    (insert-file-contents
     file nil (max 0 (- (file-attribute-size (file-attributes file)) 200000)) nil)
    (goto-char (point-max))
    (when (re-search-backward "^## Agent ([0-9].*)$" nil t)
      (forward-line 1)
      (let* ((start (point))
             (next (re-search-forward
                    "^\\(?:## \\(?:User\\|Agent's Thoughts\\) ([0-9]\\|### Tool Call \\[\\)" nil t))
             (text (string-trim (buffer-substring-no-properties
                                 start (if next (match-beginning 0) (point-max))))))
        (list text (not next))))))

(defun local/agent-attention-message (buffer)
  "Return (TEXT FINAL-P) for BUFFER's last agent message, or nil."
  (when-let* ((file (buffer-local-value 'agent-shell--transcript-file buffer))
              ((file-readable-p file))
              (time (file-attribute-modification-time (file-attributes file))))
    (let ((cached (gethash buffer local/agent-attention-messages)))
      (unless (equal (car cached) time)
        (setq cached (cons time (local/agent-attention-read-message file)))
        (puthash buffer cached local/agent-attention-messages))
      (cdr cached))))

(defun local/agent-attention-closing (text)
  "Return the last paragraph of TEXT, where an agent asks its question.
Ignore code, links, quotes, rules, and paragraphs with only file paths.
If the last paragraph is a list, include the paragraph that introduces it."
  (let* ((clean (seq-reduce
                 (lambda (str regexp) (replace-regexp-in-string regexp "" str))
                 '("```\\(?:.\\|\n\\)*?```" "`[^`\n]*`" "https?://[^ \n)>]+"
                   "^[ \t]*>.*$" "\"[^\"\n]*\"" "“[^”\n]*”"
                   "^[ \t]*\\(?:[~/][^ \n]*\\|---+\\)[ \t]*$")
                 text))
         (paragraphs (nreverse (split-string clean "\n[ \t]*\n" t "[ \t\n]+")))
         (closing (or (car paragraphs) "")))
    (if (and (cdr paragraphs)
             (string-match-p "\\`\\(?:[-*•]\\|[0-9]+[.)]\\) " closing))
        (concat (cadr paragraphs) "\n" closing)
      closing)))

(defun local/agent-attention-question-p (text)
  "Return non-nil if the last paragraph of TEXT asks the user for something.
An offer such as \"tell me if you want this\" does not count."
  (let ((case-fold-search t)
        (closing (local/agent-attention-closing text)))
    (or (string-match-p "\\?[]\"'”’*_)]*\\(?:[ \t\n]\\|\\'\\)" closing)
        (string-match-p
         (concat "\\b\\(?:\\(?:let me know\\|tell me\\) \\(?:which\\|whether\\|what\\|how\\|where\\)"
                 "\\|please \\(?:confirm\\|choose\\|pick\\|approve\\|provide\\|share\\|reply\\|answer\\|review\\|tell\\)"
                 "\\|waiting \\(?:for\\|on\\) you"
                 "\\|needs? your \\(?:input\\|approval\\|decision\\|answer\\|confirmation\\)\\)")
         closing))))

(defun local/agent-attention-reason (buffer)
  "Return why live BUFFER needs the user, as a short string, or nil."
  (pcase (ignore-errors (agent-shell-status :shell-buffer buffer))
    ('failed "session failed")
    ('blocked "waits for your permission or answer")
    ('ready
     (pcase (local/agent-attention-message buffer)
       (`(,text ,(pred identity))
        (and (not (equal text (gethash buffer local/agent-attention-dismissed)))
             (local/agent-attention-question-p text)
             "asks you a question"))))))

(defun local/agent-attention-category (orig buffer)
  "Return `waiting' if BUFFER needs the user, else the category from ORIG."
  (let ((category (funcall orig buffer)))
    (if (and (not (eq category 'killed))
             (local/agent-attention-reason buffer))
        'waiting
      category)))

(defun local/agent-attention-last-message (buffer)
  "Return BUFFER's last agent message, tagged with why it needs the user."
  (let* ((failure (map-elt (buffer-local-value 'agent-shell--state buffer) :failure))
         (reason (local/agent-attention-reason buffer))
         (text (if failure
                   (format "%s" failure)
                 (car (local/agent-attention-message buffer)))))
    (when (and text (not (string-empty-p text)))
      (propertize text 'local/reason reason))))

(defun local/agent-attention-hint (text)
  "Return the reason that `local/agent-attention-last-message' put on TEXT."
  (and text (not (string-empty-p text))
       (get-text-property 0 'local/reason text)))

(defun local/agent-attention-watched-p (buffer)
  "Return non-nil if BUFFER is on screen in a frame that has the focus."
  (seq-some (lambda (window) (frame-focus-state (window-frame window)))
            (get-buffer-window-list buffer nil 'visible)))

(defun local/agent-attention-record (&rest _)
  "Record agent output in the current buffer, as unseen if not watched."
  (puthash (current-buffer) (float-time) agent-shell-dashboard--activity)
  (unless (local/agent-attention-watched-p (current-buffer))
    (puthash (current-buffer) t agent-shell-dashboard--unseen)))

(defun local/agent-attention-mark-seen (&rest _)
  "Mark the output of each watched session as seen."
  (dolist (buffer (hash-table-keys agent-shell-dashboard--unseen))
    (when (and (buffer-live-p buffer)
               (local/agent-attention-watched-p buffer))
      (agent-shell-dashboard--mark-seen buffer)
      (agent-shell-dashboard--schedule-refresh))))

(defvar local/agent-attention-notified (make-hash-table :test 'eq :weakness 'key)
  "Shell buffer -> the (REASON . MESSAGE) of its last notification.")

(defun local/agent-attention-notify (buffer)
  "Show one notification with a sound if BUFFER started to need the user.
Do nothing while the user looks at BUFFER."
  (when (buffer-live-p buffer)
    (let* ((reason (local/agent-attention-reason buffer))
           (key (and reason
                     (cons reason (car (local/agent-attention-message buffer))))))
      (unless (equal key (gethash buffer local/agent-attention-notified))
        (puthash buffer key local/agent-attention-notified)
        (when (and key (not (local/agent-attention-watched-p buffer)))
          (alert (concat "Agent " reason)
                 :title (agent-shell-dashboard--clean-name buffer)
                 :category 'agent)
          (my-alert-play-sound))))))

(cl-defun local/agent-attention-on-event (&key event &allow-other-keys)
  "Refresh and notify when EVENT can change who needs the user."
  (when (memq event '(status-changed permission-request permission-response
                      turn-complete error))
    (agent-shell-dashboard--schedule-refresh)
    ;; Each permission request gets its own notification.
    (when (eq event 'permission-response)
      (remhash (current-buffer) local/agent-attention-notified))
    ;; Wait until agent-shell has updated the status and the transcript.
    (run-with-timer 0.5 nil #'local/agent-attention-notify (current-buffer))))

(defun local/agent-attention-dismiss ()
  "Remove the session at point from \"Needs you\" until its next message."
  (interactive)
  (let ((buffer (or (agent-shell-dashboard--buffer-at-point)
                    (user-error "Point is not on an open session"))))
    (unless (eq (agent-shell-status :shell-buffer buffer) 'ready)
      (user-error "Only a finished session can be dismissed"))
    (puthash buffer (car (local/agent-attention-message buffer))
             local/agent-attention-dismissed)
    (agent-shell-dashboard--mark-seen buffer)
    (agent-shell-dashboard-refresh)))

;; Question detection reads the last paragraph, so tell the agents to ask there.
;; ~/.agents/AGENTS.md holds the rule.  Codex and Claude both read that file.
(defconst local/agent-attention-rule "## Questions to the user

- If you need an answer, a decision, or an action from the user, ask for it in the last paragraph of your message.
- Write nothing after that paragraph.
- If you need nothing from the user, do not end with a question.
"
  "Section that `local/agent-attention-install-rule' adds to AGENTS.md.")

(defun local/agent-attention--append-missing (file marker text)
  "Append TEXT to FILE unless FILE has a line equal to MARKER.
Create FILE if it does not exist.  Keep all other content."
  (let ((old (if (file-exists-p file)
                 (with-temp-buffer (insert-file-contents file) (buffer-string))
               "")))
    (unless (member marker (split-string old "\n"))
      (make-directory (file-name-directory file) t)
      (write-region (concat (cond ((string-empty-p old) "")
                                  ((string-suffix-p "\n" old) "\n")
                                  (t "\n\n"))
                            text)
                    nil file t 'no-message)
      (message "Added \"%s\" to %s" marker (abbreviate-file-name file)))))

(defun local/agent-attention-install-rule (&optional home)
  "Add the question rule to the shared AGENTS.md and connect the agents to it.
Add only what is missing.  Skip an agent that has no directory in HOME,
which is the user's home directory by default."
  (interactive)
  (let* ((home (or home (expand-file-name "~/")))
         (shared (expand-file-name ".agents/AGENTS.md" home))
         (codex (expand-file-name ".codex/AGENTS.md" home))
         (claude (expand-file-name ".claude/CLAUDE.md" home))
         (heading (car (split-string local/agent-attention-rule "\n"))))
    (local/agent-attention--append-missing shared heading local/agent-attention-rule)
    (when (file-directory-p (file-name-directory codex))
      (if (or (file-exists-p codex) (file-symlink-p codex))
          ;; This does nothing if the file is already a link to the shared file.
          (local/agent-attention--append-missing codex heading local/agent-attention-rule)
        (make-symbolic-link shared codex)))
    (when (file-directory-p (file-name-directory claude))
      (local/agent-attention--append-missing
       claude "@~/.agents/AGENTS.md"
       "## Shared Instructions\n\n@~/.agents/AGENTS.md\n"))))

(defun local/agent-attention-setup ()
  "Install the attention rules in the dashboard."
  (advice-add 'agent-shell-dashboard--category :around #'local/agent-attention-category)
  (advice-add 'agent-shell-dashboard--last-agent-message :override
              #'local/agent-attention-last-message)
  (advice-add 'agent-shell-dashboard--decision-hint :override #'local/agent-attention-hint)
  (advice-add 'agent-shell-dashboard--record-activity :override #'local/agent-attention-record)
  (advice-add 'agent-shell--emit-event :after #'local/agent-attention-on-event)
  (add-hook 'window-buffer-change-functions #'local/agent-attention-mark-seen)
  (add-hook 'window-selection-change-functions #'local/agent-attention-mark-seen)
  (add-function :after after-focus-change-function #'local/agent-attention-mark-seen)
  (keymap-set agent-shell-dashboard-mode-map "d" #'local/agent-attention-dismiss))

;; The dashboard keeps the directory where it was created, so ask for one.
(defun local/agent-shell-dashboard-new-session (directory)
  "Ask for DIRECTORY and start a new agent shell in exactly that directory."
  (interactive
   (list (read-directory-name "Start agent in directory: " nil nil t)))
  (let* ((default-directory (file-name-as-directory (expand-file-name directory)))
         (agent-shell-cwd-function (lambda () default-directory)))
    (call-interactively #'agent-shell-new-shell)))

(use-package agent-shell-dashboard
  :vc (:url "https://github.com/wandersoncferreira/agent-shell-dashboard" :rev :newest)
  :after agent-shell
  :config
  (setq agent-shell-dashboard-summary-command
        (cond
         (*is-a-mac*
          '("claude" "-p" "--allowed-tools" ""))
         ((and (eq system-type 'gnu/linux) (executable-find "agy"))
          '("sh" "-c" "exec agy --model gemini-4-hydrogen-low --disable-slash-commands --print-timeout 60s -p=\"$(cat)\" 2>/dev/null"))
         ((eq system-type 'gnu/linux)
          '("agy"))))
  (advice-add 'agent-shell-dashboard--transcript-dirs :filter-return
              #'local/agent-shell-dashboard-transcript-dirs)
  (advice-add 'agent-shell-dashboard--header-field :around
              #'local/agent-shell-dashboard-header-field)
  (local/agent-attention-setup)
  (unless noninteractive
    (with-demoted-errors "Agent question rule: %S"
      (local/agent-attention-install-rule)))
  (setq agent-shell-dashboard-new-session-function
        #'local/agent-shell-dashboard-new-session)
  (setq agent-shell-dashboard-session-name-function
        #'local/agent-shell-dashboard-session-name)
  (advice-add 'agent-shell-dashboard--render :around
              #'local/agent-shell-dashboard-full-names))

(provide 'init-agent)
;;; init-agent.el ends here
