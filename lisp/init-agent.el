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
              #'local/agent-shell-dashboard-transcript-dirs))

(provide 'init-agent)
;;; init-agent.el ends here
