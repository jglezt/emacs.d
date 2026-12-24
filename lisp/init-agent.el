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

;; Visual canvas for coding agents (https://github.com/smyrgeorge/agent-ui)
(require-package 'vui)
(use-package agent-ui
  :vc (:url "https://github.com/smyrgeorge/agent-ui" :rev :newest)
  :after agent-shell
  :config
  (require 'server)
  (unless (server-running-p)
    (server-start))
  (agent-ui-mode 1))

(provide 'init-agent)
;;; init-agent.el ends here
