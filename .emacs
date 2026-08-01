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
(scroll-bar-mode 0)
(setq ring-bell-function 'ignore)
(column-number-mode)
(electric-pair-mode 1)
(setq-default fill-column 80)
(setq comment-auto-fill-only-comments t)
(add-hook 'c-mode-common-hook #'auto-fill-mode)
(setq split-height-threshold 0)
(setq split-width-threshold nil)

(require 'ansi-color)
(add-hook 'compilation-filter-hook #'ansi-color-compilation-filter)
(setq ansi-color-for-comint-mode t)
(with-eval-after-load 'esh-mode
  (add-hook 'eshell-preoutput-filter-functions #'ansi-color-apply))

(setq backup-directory-alist '(("." . "~/.emacs.d/tmp-files/")))
(setq auto-save-file-name-transforms `((".*" "~/.emacs.d/tmp-files/" t)))

(when-let* ((font (seq-find (lambda (f) (member f (font-family-list)))
                            '("Consolas" "Iosevka" "Liberation Mono"))))
  (set-face-attribute 'default nil :font (concat font "-14")))

(rc/require 'magit 'sml-mode)

(setq-default indent-tabs-mode nil)
(setq c-default-style '((c-mode . "k&r") (c++-mode . "k&r"))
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

(global-hl-line-mode 1)
(set-face-background 'hl-line "midnight blue")
(add-hook 'dired-mode-hook (lambda () (setq-local global-hl-line-mode nil) (hl-line-mode -1)))
(set-face-attribute 'font-lock-builtin-face nil :foreground "#DAB98F")
(set-face-attribute 'font-lock-comment-face nil :foreground "gray50")
(set-face-attribute 'font-lock-constant-face nil :foreground "olive drab")
(set-face-attribute 'font-lock-doc-face nil :foreground "gray50")
(set-face-attribute 'font-lock-function-name-face nil :foreground "burlywood3")
(set-face-attribute 'font-lock-keyword-face nil :foreground "DarkGoldenrod3")
(set-face-attribute 'font-lock-string-face nil :foreground "olive drab")
(set-face-attribute 'font-lock-type-face nil :foreground "burlywood3")
(set-face-attribute 'font-lock-variable-name-face nil :foreground "burlywood3")

(defun post-load-stuff ()
  (set-foreground-color "burlywood3")
  (set-background-color "#161616"))

(add-hook 'window-setup-hook #'post-load-stuff)
(global-set-key (kbd "C-,") 'duplicate-line)

(add-hook 'c-mode-hook
          (lambda ()
            (setq fill-column 80)
            (setq c-ignore-auto-fill nil)
            (setq comment-start "// ")
            (setq comment-end "")
            (auto-fill-mode 1)))


(require 'clang-format)

(defconst my-clang-format-style
  "{
    BasedOnStyle: LLVM,
    IndentWidth: 4,
    TabWidth: 4,
    UseTab: Never,
    ColumnLimit: 100,
    BreakBeforeBraces: Attach,
    SortIncludes: Never,
    IncludeBlocks: Preserve,
    PointerAlignment: Right,
    SpaceBeforeParens: ControlStatements,
    AlignConsecutiveAssignments: false,
    AlignConsecutiveDeclarations: false,
    AlignTrailingComments: true,
    IndentCaseLabels: true,
    EmptyLineBeforeAccessModifier: LogicalBlock,
    AllowShortFunctionsOnASingleLine: None,
    AllowShortBlocksOnASingleLine: Never,
    AllowShortIfStatementsOnASingleLine: Never,
    AllowShortLoopsOnASingleLine: false,
    AllowShortCaseLabelsOnASingleLine: false,
    AllowShortEnumsOnASingleLine: false
}")

(defun my-clang-format-before-save ()
  (when (derived-mode-p 'c-mode 'c++-mode)
    (let ((clang-format-style my-clang-format-style))
      (clang-format-buffer))))

(add-hook 'c-mode-common-hook
          (lambda ()
            (add-hook 'before-save-hook
                      #'my-clang-format-before-save
                      nil t)))

(custom-set-variables
 ;; custom-set-variables was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 '(duplicate-line-final-position -1)
 '(package-selected-packages nil)
 '(package-vc-selected-packages
   '((storth-mode :vc-backend Git :url "https://github.com/storth-lang/storth-mode")
     (jai-mode :vc-backend Git :url "https://github.com/valignatev/jai-mode")))
 '(warning-minimum-log-level :error))
(custom-set-faces
 ;; custom-set-faces was added by Custom.
 ;; If you edit it by hand, you could mess it up, so be careful.
 ;; Your init file should contain only one such instance.
 ;; If there is more than one, they won't work right.
 )
