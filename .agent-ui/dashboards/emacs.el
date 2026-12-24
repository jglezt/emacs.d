;;; emacs.el --- Agent UI dashboard: Emacs & .emacs.d status -*- lexical-binding: t; -*-

(agent-ui-dashboard
 :version 1
 :ui (:type "panel" :id "emacs-dashboard" :title "Emacs & .emacs.d"
      :children
      ((:type "stats" :id "emacs-stats"
        :figures ((:label "Emacs" :value "…" :face "accent")
                  (:label "Packages" :value 0 :good "none")
                  (:label "Buffers" :value 0 :good "none")
                  (:label "Modified" :value 0 :good "down")
                  (:label "Uptime" :value "…" :good "none")))
       (:type "tags" :id "git-status" :title "Repository"
        :tags ((:label "…" :face "muted")))
       (:type "table" :id "agent-packages" :title "Agent & VC packages"
        :columns ("Package" "Kind" "Version")
        :align ("left" "left" "right")
        :fill t)
       (:type "table" :id "recent-commits" :title "Recent commits"
        :columns ("Hash" "When" "Subject")
        :align ("left" "left" "left")
        :fill "Subject")))
 :every 30
 :fetch
 (lambda (dashboard)
   (let* ((bufs (buffer-list))
          (modified (length (seq-filter
                             (lambda (b)
                               (and (buffer-file-name b) (buffer-modified-p b)))
                             bufs)))
          (pkg-count (if (boundp 'package-alist) (length package-alist) 0))
          (uptime (if (fboundp 'emacs-uptime) (emacs-uptime "%h:%02m") "—"))
          (agent-rows
           (when (boundp 'package-alist)
             (let (rows)
               (dolist (entry package-alist)
                 (let* ((name (symbol-name (car entry)))
                        (desc (cadr entry))
                        (kind (package-desc-kind desc)))
                   (when (or (eq kind 'vc)
                             (string-match-p
                              "\\`\\(agent-\\|ob-agent-\\|vui\\'\\|nerd-icons\\'\\|acp\\'\\|shell-maker\\'\\)"
                              name))
                     (push (list name
                                 (if (eq kind 'vc) "vc" "elpa")
                                 (package-version-join (package-desc-version desc)))
                           rows))))
               (sort rows (lambda (a b) (string< (car a) (car b))))))))
     (agent-ui-dashboard-update
      dashboard "emacs-stats"
      :figures (list (list :label "Emacs" :value emacs-version :face "accent")
                     (list :label "Packages" :value pkg-count :good "none")
                     (list :label "Buffers" :value (length bufs) :good "none")
                     (list :label "Modified" :value modified
                           :face (if (> modified 0) "warning" "success"))
                     (list :label "Uptime" :value uptime :good "none")))
     (agent-ui-dashboard-update
      dashboard "agent-packages"
      :rows (or agent-rows '()))
     (agent-ui-dashboard-run
      dashboard '("git" "status" "--porcelain" "--branch")
      (lambda (out)
        (let* ((lines (split-string out "\n" t))
               (head (or (car lines) ""))
               (branch (if (string-match "\\`## \\([^.\n]+\\)" head)
                           (match-string 1 head)
                         "detached"))
               (ahead (when (string-match "ahead \\([0-9]+\\)" head)
                        (match-string 1 head)))
               (behind (when (string-match "behind \\([0-9]+\\)" head)
                         (match-string 1 head)))
               (dirty (length (cdr lines)))
               (tags (list (list :label (concat "branch: " branch) :face "accent"))))
          (when ahead
            (setq tags (append tags (list (list :label (concat "ahead " ahead) :face "warning")))))
          (when behind
            (setq tags (append tags (list (list :label (concat "behind " behind) :face "error")))))
          (setq tags (append tags
                             (list (if (> dirty 0)
                                       (list :label (format "%d uncommitted" dirty) :face "warning")
                                     (list :label "clean" :face "success")))))
          (agent-ui-dashboard-update dashboard "git-status" :tags tags)))
      :component "git-status" :timeout 10)
     (agent-ui-dashboard-run
      dashboard '("git" "log" "-n" "8" "--format=%h%x09%cr%x09%s")
      (lambda (out)
        (let ((rows (delq nil
                          (mapcar (lambda (line)
                                    (let ((parts (split-string line "\t")))
                                      (when (= (length parts) 3) parts)))
                                  (split-string out "\n" t)))))
          (agent-ui-dashboard-update dashboard "recent-commits" :rows rows)))
      :component "recent-commits" :timeout 10))))
