;; -*- lexical-binding: t; -*-
(add-to-list 'initial-frame-alist '(fullscreen . maximized))
(add-to-list 'default-frame-alist '(fullscreen . maximized))

(require 'package)
(package-initialize)
(add-to-list 'package-archives '("melpa"  . "https://melpa.org/packages/") t)
(add-to-list 'package-archives '("gnu"    . "https://elpa.gnu.org/packages/") t)
(add-to-list 'package-archives '("nongnu" . "https://elpa.nongnu.org/nongnu/") t)

(defvar rc/package-contents-refreshed nil)
(defun rc/package-refresh-contents-once ()
  (unless rc/package-contents-refreshed
    (setq rc/package-contents-refreshed t)
    (package-refresh-contents)))

(defun rc/require-one-package (package)
  (unless (package-installed-p package)
    (rc/package-refresh-contents-once)
    (package-install package)))

(defun rc/require (&rest packages)
  (dolist (package packages)
    (rc/require-one-package package)))

(defvar rc/site-lisp-dir (expand-file-name "~/.emacs.d/site-lisp/")
  "Directory where manually cloned packages live (pre-29 fallback).")

(defun rc/package-name-from-url (url)
  "Derive a package symbol from a git repo URL."
  (intern
   (file-name-base
    (directory-file-name
     (replace-regexp-in-string "\\.git\\'" "" url)))))

(defun rc/git-clone-install (url pkg)
  "Fallback installer: shallow-clone URL into `rc/site-lisp-dir', add to load-path."
  (make-directory rc/site-lisp-dir t)
  (let ((dest (expand-file-name (symbol-name pkg) rc/site-lisp-dir)))
    (unless (file-directory-p dest)
      (unless (zerop (call-process "git" nil "*rc-git*" t
                                   "clone" "--depth" "1" url dest))
        (error "git clone of %s failed (see *rc-git* buffer)" url)))
    (add-to-list 'load-path dest)
    (require pkg nil t)))

(defun rc/require-url (url &optional name)
  "Install the package hosted at git URL if it is not already present.
Never aborts startup: install failures are reported, not raised."
  (let ((pkg (or name (rc/package-name-from-url url))))
    (unless (package-installed-p pkg)
      (condition-case err
          (if (fboundp 'package-vc-install)
              (package-vc-install url)
            (rc/git-clone-install url pkg))
        (error (message "rc: failed to install %s: %s"
                        pkg (error-message-string err)))))
    pkg))

(setq inhibit-startup-screen t)
(tool-bar-mode 0)
(menu-bar-mode 0)
(setq ring-bell-function 'ignore)
(column-number-mode)
(electric-pair-mode 1)
(setq-default fill-column 80)
(setq comment-auto-fill-only-comments t)
(add-hook 'c-mode-common-hook #'auto-fill-mode)
(setq split-height-threshold 0)
(setq split-width-threshold nil)
(setq require-final-newline nil)
(setq mode-require-final-newline nil)

(require 'ansi-color)
(add-hook 'compilation-filter-hook #'ansi-color-compilation-filter)
(setq ansi-color-for-comint-mode t)
(with-eval-after-load 'esh-mode
  (add-hook 'eshell-preoutput-filter-functions #'ansi-color-apply))

(setq backup-directory-alist '(("." . "~/.emacs.d/tmp-files/")))
(setq auto-save-file-name-transforms `((".*" "~/.emacs.d/tmp-files/" t)))

(when-let* ((font (seq-find (lambda (f) (member f (font-family-list)))
                            '("Hack" "Iosevka" "Consolas" "Liberation Mono"))))

  (set-face-attribute 'default nil :font (concat font "-13")))

(rc/require 'magit 'sml-mode)

(rc/require-url "https://github.com/rexim/simpc-mode")
(require 'simpc-mode)
(add-to-list 'auto-mode-alist '("\\.[hc]\\(pp\\)?\\'" . simpc-mode))
(rc/require-url "https://github.com/valignatev/jai-mode")
(when (require 'jai-mode nil t)
  (add-to-list 'auto-mode-alist '("\\.jai\\'" . jai-mode)))
(rc/require-url "https://github.com/storth-lang/storth-mode")

(add-hook 'jai-mode-hook
          (lambda ()
            (auto-fill-mode 1)
            (setq-local block-comment-start nil)
            (setq-local block-comment-end nil)))

(defvar-local seg/save-declined-tick nil
  "`buffer-modified-tick' captured when you last declined to save this buffer.")

(defun seg/buffer-save-declined-p ()
  "Non-nil if this buffer was declined and hasn't changed since."
  (and seg/save-declined-tick
       (= seg/save-declined-tick (buffer-modified-tick))))

(defun seg/save-some-buffers-skip-declined (orig &rest args)
  "Hide already-declined, unchanged file buffers from `save-some-buffers',
then restore their modified state so the indicator is not lost."
  (let (hidden)
    (unwind-protect
        (progn
          (dolist (buf (buffer-list))
            (with-current-buffer buf
              (when (and buffer-file-name
                         (buffer-modified-p)
                         (seg/buffer-save-declined-p))
                (push buf hidden)
                (restore-buffer-modified-p nil))))
          (apply orig args))
      (dolist (buf hidden)
        (when (buffer-live-p buf)
          (with-current-buffer buf
            (restore-buffer-modified-p t)
            (setq seg/save-declined-tick (buffer-modified-tick))))))))

(defun seg/record-declined-saves (&rest _)
  "Remember every file buffer still unsaved after a save prompt."
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (and buffer-file-name (buffer-modified-p))
        (setq seg/save-declined-tick (buffer-modified-tick))))))

(advice-add 'save-some-buffers :around #'seg/save-some-buffers-skip-declined)
(advice-add 'save-some-buffers :after  #'seg/record-declined-saves)
(add-hook 'before-save-hook #'delete-trailing-whitespace)

(setq make-backup-files nil)
(setq auto-save-default nil)
(setq create-lockfiles nil)

(require 'dired-x)
(setq dired-omit-files
      (concat dired-omit-files "\\|^\\..+$"))
(setq-default dired-dwim-target t)
(setq dired-listing-switches "-alh")
(setq dired-mouse-drag-files t)

(rc/require 'naysayer-theme 'rust-mode 'sml-mode 'zig-mode 'naga-theme)
(global-set-key (kbd "C-,") 'duplicate-line)
(global-hl-line-mode)
(scroll-bar-mode 0)
(global-display-line-numbers-mode 0)

(add-hook 'c-mode-hook
          (lambda ()
            (setq fill-column 80)
            (setq c-ignore-auto-fill nil)
            (setq comment-start "// ")
            (setq comment-end "")
            (auto-fill-mode 1)))

(rc/require 'multiple-cursors)
(global-set-key (kbd "C-S-c C-S-c") 'mc/edit-lines)
(global-set-key (kbd "C->")         'mc/mark-next-like-this)
(global-set-key (kbd "C-<")         'mc/mark-previous-like-this)
(global-set-key (kbd "C-c C-<")     'mc/mark-all-like-this)
(global-set-key (kbd "C-\"")        'mc/skip-to-next-like-this)
(global-set-key (kbd "C-:")         'mc/skip-to-previous-like-this)

(rc/require 'ef-themes 'gruber-darker-theme)
(rc/require 'smex 'ido-completing-read+ 'nasm-mode)
(require 'ido-completing-read+)
(ido-mode 1)
(ido-everywhere 1)
(ido-ubiquitous-mode 1)
(global-set-key (kbd "M-x") 'smex)
(global-set-key (kbd "C-x M-x") 'execute-extended-command)

(defun my/disable-bold-and-italic (theme &optional no-confirm no-enable)
  (mapc #'disable-theme
        (remq theme custom-enabled-themes))
  (set-face-italic 'italic nil)
  (set-face-bold 'bold nil))

(advice-add 'load-theme :after #'my/disable-bold-and-italic)

(rc/require 'exwm)

(require 'exwm)

(setq exwm-workspace-number 5)

(setq exwm-input-global-keys
      `(([?\s-r] . exwm-reset)
        ([?\s-f] . exwm-layout-toggle-fullscreen)))

(setq exwm-input-prefix-keys
      '(?\C-x
        ?\C-u
        ?\C-h
        ?\M-x
        ?\M-:
        ?\C-g))

(setq exwm-workspace-show-all-buffers t)
(setq exwm-layout-show-all-buffers t)

(setq exwm-workspace-index-map (lambda (index) (number-to-string (1+ index))))
(dotimes (i 10)
  (exwm-input-set-key (kbd (format "s-%d" i))
                      `(lambda () (interactive) (exwm-workspace-switch-create (1- ,i)))))

(add-hook 'exwm-init-hook (lambda () (exwm-workspace-switch-create 0)))
(rc/require 'exwm-modeline)
(exwm-modeline-mode)

(require 'subr-x)

(defun my/installed-applications ()
  "Return names of applications available through desktop files."
  (let ((dirs '("/usr/share/applications/"
                "/usr/local/share/applications/"
                "~/.local/share/applications/"))
        apps)
    (dolist (dir dirs)
      (setq dir (expand-file-name dir))
      (when (file-directory-p dir)
        (dolist (file (directory-files dir t "\\.desktop\\'"))
          (with-temp-buffer
            (insert-file-contents file)
            (when (re-search-forward
                   "^Name=\\(.+\\)$" nil t)
              (let ((name (string-trim (match-string 1))))
                (unless (member name apps)
                 (push name apps))))))))
    (sort apps #'string-lessp)))


(defun my/application-command (name)
  "Return the Exec command for desktop application NAME."
  (catch 'command
    (dolist (dir '("/usr/share/applications/"
                   "/usr/local/share/applications/"
                   "~/.local/share/applications/"))
      (setq dir (expand-file-name dir))
      (when (file-directory-p dir)
        (dolist (file (directory-files dir t "\\.desktop\\'"))
          (with-temp-buffer
            (insert-file-contents file)
            (when (and (re-search-forward
                        "^Name=\\(.+\\)$" nil t)
                       (string= (string-trim (match-string 1)) name)
                       (re-search-forward
                        "^Exec=\\(.+\\)$" nil t))
              (throw 'command (string-trim (match-string 1))))))))))


(defun my/launch-application ()
  "Launch an installed desktop application using IDO."
  (interactive)
  (let* ((apps (my/installed-applications))
         (name (ido-completing-read "Launch application: " apps)))
    (when (and name (not (string-empty-p name)))
      (let ((command (my/application-command name)))
        (when command
          ;; Desktop files can contain field codes such as %U and %f.
          ;; Remove them before passing the command to the shell.
          (setq command
                (replace-regexp-in-string
                 "[ \t]+%[fFuUdDnNickvm]" ""
                 command))
          (start-process-shell-command
           name nil command))))))

(setq exwm-workspace-minibuffer-position 'bottom)
(exwm-wm-mode)
(rc/require 'vterm)
(exwm-input-set-key (kbd "s-<return>") #'vterm)
(exwm-input-set-key (kbd "s-d") #'my/launch-application)

(defun ivy/exwm-rename ()
  (exwm-workspace-rename-buffer exwm-title))
(add-hook 'exwm-update-title-hook #'ivy/exwm-rename)

(custom-set-variables
 ;; custom-set-variables was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 '(custom-enabled-themes '(naga))
 '(custom-safe-themes
   '("e363798cd73212f929b3c184410a60c78961c789c38f363280937ce811704c44"
     "b89b6d95670712b8742f4391416483a29d4315323a218600590160e132c70ec8"
     "2dd2fe7575d76094652d9e04de604db1cd1cdf1582e1494bc646b2a6e402afb0"
     "5cb84685a211fb46e47ca355dc91e52adf0c185dc0603cfe27c63855f200dd1f"
     "cc8e6619a14298073d987046081c541b8b3854a6446497bdc254c3fad065cc30"
     "f76e34f676ac1fbce608c5f38033c35e370509619b9a3acd02a518ef58b01107"
     "2b0531a540f4b51e524f551ed7374099f9d743b4de458ade0c52ba18ee6bfe46"
     "854b81231db83bc217b0c8671f23ec92163a96b28f045ff879bba738a9ed88bb"
     "f2f42f0b7c53736840fc3ff5751235e3b87cc535b04ddaf3423e2926548bfbb4"
     "5e2b82d4d3c794cdc1d46fe2a6ca54efed4df7caaefa3e80d6f566a9a24bc881"
     "374ba7157893123caaf89df302153ce57c16e4ad4b51f127b9306b80560a6a2d"
     "998bc02f2e52205ad06df88a14d53168aef1ec1bbcc6fe2b0cd15fed8e5c8dae"
     "09276f492e8e604d9a0821ef82f27ce58b831f90f49f986b4d93a006c12dbcdb"
     "01a9797244146bbae39b18ef37e6f2ca5bebded90d9fe3a2f342a9e863aaa4fd" default))
 '(duplicate-line-final-position 1)
 '(package-selected-packages
   '(ef-themes exwm exwm-modeline gruber-darker-theme jai-mode multiple-cursors
	       naga-theme naysayer-theme rust-mode storth-mode vertico vterm
	       zig-mode))
 '(package-vc-selected-packages
   '((storth-mode :vc-backend Git :url "https://github.com/storth-lang/storth-mode")
     (jai-mode :vc-backend Git :url "https://github.com/valignatev/jai-mode"))))
(custom-set-faces
 ;; custom-set-faces was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 )