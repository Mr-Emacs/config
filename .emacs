;; -*- lexical-binding: t; -*-
(add-to-list 'initial-frame-alist '(fullscreen . maximized))
(add-to-list 'default-frame-alist '(fullscreen . maximized))

(require 'package)
(package-initialize)
(add-to-list 'package-archives '("melpa"  . "https://melpa.org/packages/") t)
(add-to-list 'package-archives '("gnu"    . "https://elpa.gnu.org/packages/") t)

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

;; (rc/require-url "https://github.com/rexim/simpc-mode")
;; (require 'simpc-mode)
;; (add-to-list 'auto-mode-alist '("\\.[hc]\\(pp\\)?\\'" . simpc-mode))
(setq-default indent-tabs-mode nil)
(setq-default tab-width 4)
(setq-default c-basic-offset 4)
(setq c-default-style '((c-mode . "k&r")
                        (c++-mode . "k&r"))
      c-basic-offset 4)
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

(rc/require 'rust-mode 'sml-mode 'zig-mode 'naga-theme)
(global-set-key (kbd "C-,") 'duplicate-line)
(global-hl-line-mode 0)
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

(fido-mode 1)

(rc/require 'dash)
(require 'dash)

(rc/require 'dash-functional)
(require 'dash-functional)
(defun rc/require-theme (theme)
  (let ((theme-package (->> theme
                            (symbol-name)
                            (funcall (-flip #'concat) "-theme")
                            (intern))))
    (rc/require theme-package)
    (load-theme theme t)))

(rc/require-theme 'naysayer)
(set-cursor-color "lightgreen")
(global-set-key [C-return] 'save-buffer)

(defun my/disable-bold-and-italic (theme &optional no-confirm no-enable)
  (mapc #'disable-theme
        (remq theme custom-enabled-themes))
  (set-face-italic 'italic nil)
  (set-face-bold 'bold nil))

(advice-add 'load-theme :after #'my/disable-bold-and-italic)

(defvar my/msvc-vcvarsall-path
  "C:/Program Files/Microsoft Visual Studio/18/Community/VC/Auxiliary/Build/vcvarsall.bat"
  "Path to vcvarsall.bat for MSVC.")

(setq my/msvc-vcvarsall-path
      "C:/Program Files (x86)/Microsoft Visual Studio/2019/Community/VC/Auxiliary/Build/vcvarsall.bat")

(defun setup-msvc ()
  (interactive)
  (when (eq system-type 'windows-nt)
    (let* ((vcvarsall my/msvc-vcvarsall-path)
           (output (shell-command-to-string
                    (concat "cmd /c \"\"" vcvarsall "\" x64 && set\""))))
      (dolist (line (split-string output "\n"))
        (when (string-match "^\\([^=]+\\)=\\(.*\\)$" line)
          (let ((var (match-string 1 line))
                (val (match-string 2 line)))
            (setenv var val)
            (when (string= var "PATH")
              (setq exec-path (split-string val ";")))))))))

(global-unset-key [mouse-2])
(setup-msvc)

(when (eq system-type 'gnu/linux)
  (rc/require 'exec-path-from-shell)
  (exec-path-from-shell-initialize)
  (when (memq window-system '(mac ns x))
    (require 'exec-path-from-shell)
    (exec-path-from-shell-initialize)))

(when (eq system-type 'windows-nt)
  (setq shell-file-name "powershell")
  (setq shell-command-switch "-Command"))

(defun grep-string (string)
  "Recursively search for STRING in the current directory."
  (interactive "sSearch: ")
  (compile
   (if (eq system-type 'windows-nt)
       (format "powershell.exe -NoProfile -Command \"Get-ChildItem -Recurse -File | Select-String -Pattern '%s'\""
               string)
     (format "grep -RIn -- '%s' ." string))))

(global-set-key (kbd "M-C-g") 'grep-string)
(defvar rc/local-lisp-dir (expand-file-name "~/.emacs.local/"))

(defun rc/github-blob-url-to-raw (url)
  (if (string-match "^https://github\\.com/\\([^/]+\\)/\\([^/]+\\)/blob/\\(.*\\)$" url)
      (format "https://raw.githubusercontent.com/%s/%s/%s"
              (match-string 1 url)
              (match-string 2 url)
              (match-string 3 url))
    url))

(defun rc/require-file-url (url &optional name)
  (require 'url)
  (make-directory rc/local-lisp-dir t)
  (let* ((raw-url (rc/github-blob-url-to-raw url))
         (pkg (or name (intern (file-name-base raw-url))))
         (dest (expand-file-name (concat (symbol-name pkg) ".el") rc/local-lisp-dir)))
    (unless (featurep pkg)
      (unless (file-exists-p dest)
        (condition-case err
            (url-copy-file raw-url dest t)
          (error (message "rc: failed to download %s: %s" raw-url (error-message-string err)))))
      (when (file-exists-p dest)
        (add-to-list 'load-path rc/local-lisp-dir)
        (require pkg nil t)))
    pkg))

(rc/require-file-url "https://github.com/rexim/dotfiles/blob/master/.emacs.local/tatr.el")

(custom-set-variables
 ;; custom-set-variables was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 '(duplicate-line-final-position 1)
 '(package-selected-packages '(emacs_witness helm))
 '(package-vc-selected-packages
   '((emacs_witness :vc-backend Git :url
                    "https://github.com/ryanpcmcquen/emacs_witness")
     (simpc-mode :vc-backend Git :url "https://github.com/rexim/simpc-mode"))))
(custom-set-faces
 ;; custom-set-faces was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 )
