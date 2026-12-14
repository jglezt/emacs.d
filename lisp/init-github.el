;;; init-github.el --- Github integration -*- lexical-binding: t -*-
;;; Commentary:
;;; Code:

(require 'init-git)

(maybe-require-package 'yagist)
(require-package 'bug-reference-github)
(add-hook 'prog-mode-hook 'bug-reference-prog-mode)

(maybe-require-package 'github-clone)
(maybe-require-package 'forge)
(when (maybe-require-package 'pr-review)
  ;; pr-review only calls mergePullRequest, which GitHub rejects when the
  ;; base branch uses a merge queue.  Add enqueue/dequeue actions.
  (with-eval-after-load 'pr-review
    (defun local/pr-review-add-merge-queue-fields (orig name)
      "Request merge queue fields in the get-pull-request query."
      (let ((query (funcall orig name)))
        (if (and (eq name 'get-pull-request)
                 (string-match "^\\( *\\)isDraft$" query))
            (replace-match "\\1isDraft\n\\1isMergeQueueEnabled\n\\1isInMergeQueue"
                           t nil query)
          query)))
    (advice-add 'pr-review--get-graphql :around 'local/pr-review-add-merge-queue-fields)

    (defun local/pr-review-merge-queue-action ()
      "Return \\='enqueue, \\='dequeue or nil for the current PR."
      (let-alist pr-review--pr-info
        (when (and (equal .state "OPEN") (eq .isMergeQueueEnabled t))
          (if (eq .isInMergeQueue t) 'dequeue 'enqueue))))

    (defun local/pr-review-enqueue ()
      "Add the current PR to the merge queue."
      (interactive)
      (unless (eq (local/pr-review-merge-queue-action) 'enqueue)
        (user-error "Cannot add this PR to a merge queue"))
      (when (y-or-n-p "Really add this PR to the merge queue? ")
        (pr-review--execute-graphql-raw
         "mutation($input: EnqueuePullRequestInput!) {
  enqueuePullRequest(input: $input) { mergeQueueEntry { id } }
}"
         `((input . ((pullRequestId . ,(alist-get 'id pr-review--pr-info))))))
        (pr-review-refresh)))

    (defun local/pr-review-dequeue ()
      "Remove the current PR from the merge queue."
      (interactive)
      (unless (eq (local/pr-review-merge-queue-action) 'dequeue)
        (user-error "This PR is not in a merge queue"))
      (when (y-or-n-p "Really remove this PR from the merge queue? ")
        (pr-review--execute-graphql-raw
         "mutation($input: DequeuePullRequestInput!) {
  dequeuePullRequest(input: $input) { mergeQueueEntry { id } }
}"
         `((input . ((id . ,(alist-get 'id pr-review--pr-info))))))
        (pr-review-refresh)))

    (defun local/pr-review-merge-queue-label (action)
      (pcase action
        ('enqueue "ADD TO MERGE QUEUE")
        ('dequeue "REMOVE FROM MERGE QUEUE")))

    (defun local/pr-review-merge-queue-run (action)
      (pcase action
        ('enqueue (local/pr-review-enqueue))
        ('dequeue (local/pr-review-dequeue))))

    (defun local/pr-review-insert-merge-queue-button ()
      "Insert a merge queue button after the merge buttons."
      (when-let ((action (local/pr-review-merge-queue-action)))
        (insert "Merge queue: ")
        (insert-button (local/pr-review-merge-queue-label action)
                       'face 'pr-review-button-face
                       'action (lambda (_) (local/pr-review-merge-queue-run action)))
        (insert "\n")))
    (advice-add 'pr-review--insert-merge-close-reopen-action-buttons
                :after 'local/pr-review-insert-merge-queue-button)

    (defun local/pr-review-general-interactive-action (orig)
      "Offer the merge queue action in `pr-review-general-interactive-action'."
      (let ((queue-action (local/pr-review-merge-queue-action)))
        (if (not queue-action)
            (funcall orig)
          (let* ((close-or-reopen (pr-review--close-or-reopen-action))
                 (label (local/pr-review-merge-queue-label queue-action))
                 (action (completing-read
                          "Select action: "
                          (append pr-review--merge-methods
                                  (list label)
                                  (when close-or-reopen
                                    (list (upcase (symbol-name close-or-reopen)))))
                          nil 'require-match)))
            (cond
             ((member action pr-review--merge-methods) (pr-review-merge action))
             ((equal action label) (local/pr-review-merge-queue-run queue-action))
             (t (pr-review-close-or-reopen)))))))
    (advice-add 'pr-review-general-interactive-action
                :around 'local/pr-review-general-interactive-action)))

(when (maybe-require-package 'flymake-actionlint)
  (add-hook 'yaml-mode-hook 'flymake-actionlint-action-load-when-actions-file))

(provide 'init-github)
;;; init-github.el ends here
