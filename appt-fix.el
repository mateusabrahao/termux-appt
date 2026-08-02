(global-auto-revert-mode 1)

(setq auto-revert-verbose nil)

(require 'appt)

(defvar my/appt-notified (make-hash-table :test #'equal))

(defvar my/appt-notified-file
  (expand-file-name "appt-notified.el" user-emacs-directory))

(defun my/appt-save-notified ()
  (with-temp-file my/appt-notified-file
    (let ((today (format-time-string "%Y-%m-%d"))
          (entries '()))
      (maphash (lambda (k _v) (push k entries)) my/appt-notified)
      (prin1 (list today entries) (current-buffer)))))

(defun my/appt-load-notified ()
  (when (file-exists-p my/appt-notified-file)
    (ignore-errors
      (with-temp-buffer
        (insert-file-contents my/appt-notified-file)
        (goto-char (point-min))
        (let* ((data (read (current-buffer)))
               (saved-date (car data))
               (entries (cadr data))
               (today (format-time-string "%Y-%m-%d")))
          (when (string= saved-date today)
            (dolist (k entries)
              (puthash k t my/appt-notified))))))))

(my/appt-load-notified)

(defun my/appt-key (appt)
  (list (caar appt)
        (substring-no-properties (cadr appt))
        (nth 3 appt)))

(defun my/appt-prune-notified ()
  (let ((alive (make-hash-table :test #'equal))
        stale)
    (dolist (appt appt-time-msg-list)
      (puthash (my/appt-key appt) t alive))
    (maphash (lambda (k _v)
               (unless (gethash k alive)
                 (push k stale)))
             my/appt-notified)
    (dolist (k stale)
      (remhash k my/appt-notified))))

(defun my/appt-check (&optional force)
  (interactive "P")
  (let* ((prev-appt-mode-string appt-mode-string)
         (prev-appt-display-count appt-display-count)
         (now (decode-time))
         (now-mins (+ (* 60 (decoded-time-hour now))
                      (decoded-time-minute now)))
         (new-day-p (or (null appt-prev-comp-time)
                        (< now-mins appt-prev-comp-time)))
         appt-mins appt-warn-time min-to-app
         min-list string-list
         display-min-list display-string-list)
    (save-excursion
      (when (or force new-day-p)
        (when new-day-p
          (clrhash my/appt-notified)
          (my/appt-save-notified))
        (ignore-errors
          (let ((diary-hook (if (memq #'appt-make-list diary-hook)
                                diary-hook
                              (cons #'appt-make-list diary-hook))))
            (if appt-display-diary
                (diary)
              (diary-list-entries (calendar-current-date) 1 t)))))

      (setq appt-prev-comp-time now-mins
            appt-mode-string nil
            appt-display-count 0)

      (dolist (appt appt-time-msg-list)
        (let ((appt-key (my/appt-key appt)))
          (if (< (setq appt-mins (caar appt)) now-mins)
              (progn
                (remhash appt-key my/appt-notified)
                (setq appt-time-msg-list (cdr appt-time-msg-list)))
            (setq appt-warn-time (or (nth 3 appt) appt-message-warning-time)
                  min-to-app (- appt-mins now-mins))
            (when (and (< appt-mins appt-warn-time)
                       (> (+ now-mins appt-warn-time) appt-max-time))
              (setq min-to-app (+ (- (1+ appt-max-time) now-mins)
                                  appt-mins)))
            (when (and (<= min-to-app appt-warn-time)
                       (>= min-to-app 0))
              (push min-to-app min-list)
              (push (cadr appt) string-list)
              (unless (gethash appt-key my/appt-notified)
                (puthash appt-key t my/appt-notified)
                (my/appt-save-notified)
                (push min-to-app display-min-list)
                (push (cadr appt) display-string-list))
              (when (zerop min-to-app)
                (remhash appt-key my/appt-notified)
                (setq appt-time-msg-list
                      (delete appt appt-time-msg-list)))))))

      (when display-min-list
        (setq display-min-list (nreverse display-min-list)
              display-string-list (nreverse display-string-list))
        (appt-display-message display-string-list display-min-list))

      (when min-list
        (setq min-list (nreverse min-list)
              string-list (nreverse string-list))
        (when appt-display-mode-line
          (setq appt-mode-string
                (concat
                 (propertize
                  (appt-mode-line (mapcar #'number-to-string min-list) t)
                  'face 'appt-notification)
                 " ")))
        (setq appt-display-count
              (if (equal '(0) min-list)
                  0
                (1+ prev-appt-display-count))))

      (when (and appt-display-mode-line
                 (not (string-equal appt-mode-string prev-appt-mode-string)))
        (force-mode-line-update t)
        (when appt-mode-string
          (sit-for 0))))))

(advice-add 'appt-check :override #'my/appt-check)

(setq appt-display-interval 30)
(setq appt-message-warning-time 30)
(setq appt-display-mode-line nil)
(setq appt-display-format 'window)

(appt-activate 1)

(after! org
  (defun my/org-agenda-to-appt ()
    (setq appt-time-msg-list nil)
    (org-agenda-to-appt)
    (let ((today (calendar-current-date))
          (default-time "8:30"))
      (dolist (file (org-agenda-files))
        (with-current-buffer (find-file-noselect file)
          (org-with-wide-buffer
           (goto-char (point-min))
           (while (re-search-forward org-scheduled-time-regexp nil t)
             (let ((ts (match-string 1)))
               (when (and ts
                          (not (string-match-p "[0-9]\\{1,2\\}:[0-9]\\{2\\}" ts))
                          (let ((dt (org-date-to-gregorian ts)))
                            (and dt (calendar-date-equal dt today))))
                 (let* ((todo (org-get-todo-state))
                        (heading (org-get-heading t t t t))
                        (full-heading (if todo
                                          (concat todo " " heading)
                                        heading)))
                   (when (and heading
                              (not (org-entry-is-done-p)))
                     (appt-add default-time full-heading))))))
           (goto-char (point-min))
           (while (re-search-forward org-deadline-time-regexp nil t)
             (let ((ts (match-string 1)))
               (when (and ts
                          (not (string-match-p "[0-9]\\{1,2\\}:[0-9]\\{2\\}" ts))
                          (let ((dt (org-date-to-gregorian ts)))
                            (and dt (calendar-date-equal dt today))))
                 (let* ((todo (org-get-todo-state))
                        (heading (org-get-heading t t t t))
                        (full-heading (if todo
                                          (concat todo " " heading)
                                        heading)))
                   (when (and heading
                              (not (org-entry-is-done-p)))
                     (appt-add default-time full-heading))))))))))
    (my/appt-prune-notified)
      (appt-check))

  (run-at-time 1 nil #'my/org-agenda-to-appt)

  (add-hook 'after-save-hook
            (lambda ()
              (when (derived-mode-p 'org-mode)
                (my/org-agenda-to-appt))))

  (defun my/termux-notification (min-to-app _new-time msg)
    (let ((mins (if (listp min-to-app) min-to-app (list min-to-app)))
          (msgs (if (listp msg) msg (list msg)))
          (counter 0))
      (while msgs
        (let* ((raw (substring-no-properties (car msgs)))
               (title (if (string-match "^[0-9]+:[0-9]+ \\(.*\\)" raw)
                          (match-string 1 raw)
                        raw))
               (id (format "appt-%s-%d" (format-time-string "%H%M%S") counter)))
          (start-process
           "termux-notification"
           nil
           "termux-notification"
           "--id" id
           "--title" title
           "--priority" "high")
          (setq counter (1+ counter)))
        (setq mins (cdr mins)
              msgs (cdr msgs)))))

  (setq appt-disp-window-function #'my/termux-notification)
  (setq appt-delete-window-function #'ignore)

  (run-at-time 30 300 #'my/org-agenda-to-appt))
