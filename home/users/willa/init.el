;;; init.el --- Willa's Emacs configuration  -*- lexical-binding: t -*-

;; This file is your Emacs configuration. Emacs reads it every time it
;; starts. It lives in the dotfiles repo at home/users/willa/init.el; after
;; you change it there, the change reaches ~/.emacs.d/init.el with a
;; rebuild (ask Dad to run it).
;;
;; It is written in Emacs Lisp. Every line that starts with ;; is a comment
;; and does nothing. Everything here is built into Emacs: no packages yet.
;;
;; Ways to learn more, from inside Emacs:
;;   C-h t      the tutorial (start here!)
;;   C-h v      describe a variable, like `tab-width' below
;;   C-h f      describe a function, like `global-display-line-numbers-mode'
;;   C-h k      press a key and Emacs says what it does
;;
;; To try a line without restarting: put the cursor after its closing
;; parenthesis and press C-x C-e.

;;; Looks

;; No splash screen; open straight to the *scratch* buffer.
(setq inhibit-startup-screen t)

;; A dark theme that ships with Emacs. Try `modus-operandi' for a light one,
;; or M-x load-theme to look at the others.
(load-theme 'modus-vivendi t)

;; Bigger text. The number is tenths of a point: 140 means 14 pt.
(set-face-attribute 'default nil :height 140)

;; Line numbers in files with code, and the column number at the bottom.
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(column-number-mode 1)

;; Highlight the matching parenthesis.
(show-paren-mode 1)

;;; Editing

;; Spaces, not tab characters, and 4 of them per indent.
(setq-default indent-tabs-mode nil)
(setq-default tab-width 4)

;; Typing ( also types ), and the same for [ ] { } and quotes.
(electric-pair-mode 1)

;; Typing over selected text replaces it, as in most other editors.
(delete-selection-mode 1)

;; Reload a file when it changes on disk (for example after `git pull').
(global-auto-revert-mode 1)

;;; Finding things

;; Suggestions as you type, for M-x commands and when opening files (C-x C-f).
(fido-vertical-mode 1)

;; After you press the start of a key combination (like C-x) and wait,
;; a list pops up with the keys that can come next.
(which-key-mode 1)

;; Remember recently opened files (M-x recentf-open) and what you typed
;; into the minibuffer last time.
(recentf-mode 1)
(savehist-mode 1)

;;; Files Emacs writes

;; This file is read-only (Nix manages it), so settings you change with
;; M-x customize are saved in their own file instead.
(setq custom-file (locate-user-emacs-file "custom.el"))
(load custom-file 'noerror)

;; Keep backup files (file.txt~) in one folder instead of next to your files.
(setq backup-directory-alist
      `(("." . ,(locate-user-emacs-file "backups"))))

;;; init.el ends here
