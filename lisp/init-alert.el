;;; init-alert.el --- Desktop notifications for agenda items -*- lexical-binding: t -*-
;;; Commentary:

;; Show a desktop notification before each timed item in the Org agenda.
;; This works on macOS and Linux:
;;
;;   org-agenda-files -> `org-agenda-to-appt' -> `appt' -> `alert' -> desktop
;;
;; To change the warning time of one item, set its APPT_WARNTIME property to a
;; number of minutes.  Items without a time of day do not cause a notification.

;;; Code:

(require-package 'alert)
(require 'appt)
(require 'cl-lib)
(require 'seq)

(defvar my-alert-lead-times '(10 1)
  "Minutes before an item starts at which to show a notification.")

(defvar my-alert-refresh-minutes 5
  "Number of minutes between two scans of the agenda files.")

(defvar my-alert--timer nil
  "Timer that scans the agenda files.")

(defvar my-alert--sent nil
  "Notifications sent today, as (DATE . KEYS).")


;;; Notification style

(setq alert-default-style
      (cond (*is-a-mac* 'osx-notifier)
            ((featurep 'dbusbind) 'notifications)
            ((executable-find "notify-send") 'libnotify)
            (t 'message)))


;;; Sound

(defvar my-alert-sound-directory
  (if *is-a-mac* "/System/Library/Sounds/" "/usr/share/sounds/freedesktop/stereo/")
  "Directory from which `my-alert-choose-sound' offers sounds.")

(defcustom my-alert-sound
  (expand-file-name (if *is-a-mac* "Glass.aiff" "message-new-instant.oga")
                    my-alert-sound-directory)
  "Sound file to play with an agenda notification, or nil for no sound."
  :group 'alert
  :type '(choice (const :tag "No sound" nil) file))

(defun my-alert-play-sound (&optional file)
  "Play the sound FILE, or `my-alert-sound' by default, without blocking Emacs."
  (interactive)
  (let ((file (or file my-alert-sound))
        (player (seq-some #'executable-find '("afplay" "pw-play" "paplay"))))
    (cond
     ((null file))
     ((not (file-readable-p file)) (message "Alert sound not found: %s" file))
     ((not player) (message "No sound player found: install pw-play or paplay"))
     (t (make-process :name "my-alert-sound" :noquery t
                      :command (list player (expand-file-name file)))))))

(defun my-alert-choose-sound (file)
  "Play the sound FILE and save it as the sound for agenda notifications."
  (interactive
   (list (expand-file-name
          (completing-read "Alert sound: "
                           (directory-files my-alert-sound-directory nil "\\`[^.]")
                           nil t)
          my-alert-sound-directory)))
  (my-alert-play-sound file)
  (customize-save-variable 'my-alert-sound file))


;;; Reminders

(defun my-alert--new-p (text minutes)
  "Return non-nil if the item TEXT, due in MINUTES, needs a notification.
Record the notification, so that each lead time is used once per item."
  (let ((today (format-time-string "%F"))
        ;; Use the nearest lead time, not an exact match.  A reminder is then
        ;; late, not lost, if the computer was asleep at the exact minute.
        (lead (car (sort (seq-filter (lambda (lead) (<= minutes lead))
                                     my-alert-lead-times)
                         #'<))))
    (unless (equal (car my-alert--sent) today)
      (setq my-alert--sent (list today)))
    ;; Without a lead time, APPT_WARNTIME asked for an earlier reminder.
    (let ((key (cons text (or lead 'early))))
      (unless (member key (cdr my-alert--sent))
        (push key (cdr my-alert--sent))
        t))))

(defun my-alert-appt-display (minutes _time text)
  "Show a notification for each item in TEXT, due in MINUTES.
Both can be a string or a list of strings.  See `appt-disp-window-function'."
  (let (notified)
    (cl-mapc (lambda (mins item)
               (let ((mins (string-to-number mins)))
                 (when (my-alert--new-p item mins)
                   (setq notified t)
                   (alert (substring-no-properties item)
                          :title (if (zerop mins) "Now" (format "In %d min" mins))
                          :category 'agenda))))
             (ensure-list minutes)
             (ensure-list text))
    ;; Play one sound, even if several items are due.
    (when notified (my-alert-play-sound))))

(defun my-alert-refresh ()
  "Read today's timed items from the agenda files."
  (interactive)
  (let ((org-agenda-skip-unavailable-files t)
        (inhibit-message t)
        (message-log-max nil))
    (org-agenda-to-appt t)))

(defun my-alert-enable ()
  "Start agenda notifications."
  (interactive)
  (require 'org-agenda)
  (setq appt-message-warning-time (apply #'max my-alert-lead-times)
        ;; Check every minute.  `my-alert--new-p' prevents repetition.
        appt-display-interval 1
        appt-display-format 'window
        appt-disp-window-function #'my-alert-appt-display
        appt-delete-window-function #'ignore
        appt-audible nil)
  (appt-activate 1)
  (when (timerp my-alert--timer) (cancel-timer my-alert--timer))
  (setq my-alert--timer
        (run-with-timer 5 (* 60 my-alert-refresh-minutes) #'my-alert-refresh)))

(defun my-alert-disable ()
  "Stop agenda notifications."
  (interactive)
  (when (timerp my-alert--timer) (cancel-timer my-alert--timer))
  (setq my-alert--timer nil)
  (appt-activate -1))

(defun my-alert-test ()
  "Show a test notification and play its sound."
  (interactive)
  (alert "Agenda notifications work" :title "Emacs")
  (my-alert-play-sound))

(unless noninteractive
  (add-hook 'after-init-hook #'my-alert-enable))

(provide 'init-alert)
;;; init-alert.el ends here
