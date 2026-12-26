;;; nix-converter-transient.el --- A transient interface for nix-converter  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Théo Bori

;; Author: Théo Bori <theobori@disroot.org>
;; Maintainer: Théo Bori <theobori@disroot.org>
;; Keywords: tools
;; URL: https://github.com/theobori/nix-converter-transient
;; Version: 1.0.0
;; Package-Requires: ((emacs "30.1") (transient "0.12"))

;; This file is NOT part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.
;;
;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.
;;
;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; nix-converter-transient is an Emacs package providing a Transient interface for the nix-converter CLI.

;;; Code:

(require 'transient)
(require 'dired)
(require 'cl-lib)

(defgroup nix-converter-transient ()
  "Transient interface for nix-converter."
  :group 'tools
  :link '(url-link :tag "GitHub Repository" "https://github.com/theobori/nix-converter-transient"))

;;;; User options

(defcustom nix-converter-transient-executable-path (executable-find "nix-converter")
  "nix-converter executable path"
  :type 'string
  :group 'nix-converter-transient)

(defcustom nix-converter-transient-extra-arguments nil
  "nix-converter executable extra arguments."
  :type '(repeat string)
  :group 'nix-converter-transient)

(defcustom nix-converter-transient-buffer-name "nix-converter-transient"
  "nix-converter transient buffer name."
  :type 'string
  :group 'nix-converter-transient)

(defconst nix-converter-transient--languages
  '("json" "yaml" "toml" "xml")
  "The available configuration languages for nix-converter.")

(defconst nix-converter-transient--sort-iterators
  '("all" "list" "hashmap")
  "The available nix-converter sort iterators keywords.")

;;;; Functions and Emacs user commands

(transient-define-argument nix-converter-transient--argument-from-nix ()
  :description "Convert Nix to a data format, instead of data format to Nix"
  :key "-n"
  :argument "--from-nix")

(transient-define-argument nix-converter-transient--argument-language ()
  :description "Configuration language name"
  :class 'transient-option
  :key "-l"
  :argument "--language="
  :reader #'nix-converter-transient--read-language)

(transient-define-argument nix-converter-transient--argument-sort-iterators ()
  :description "If possible, it sorts iterators, specify them separated by ',' like 'list,hashmap'"
  :class 'transient-option
  :key "-s"
  :argument "--sort-iterators="
  :reader #'nix-converter-transient--read-sort-iterators)

(transient-define-argument nix-converter-transient--argument-unsafe-keys ()
  :description "If possible, it skips double quotes around hashmaps keys"
  :key "-u"
  :argument "--unsafe-keys")

(transient-define-argument nix-converter-transient--argument-filename ()
  :description "Read input from a file, if unset the Emacs region is read"
  :class 'transient-option
  :key "-f"
  :argument "--filename="
  :reader #'transient-read-file)

;;;###autoload (autoload 'nix-converter-transient "nix-converter-transient" nil t)
(transient-define-prefix nix-converter-transient ()
  "Run nix-converter from region."
  ["Nix-converter options"
   (nix-converter-transient--argument-from-nix)
   (nix-converter-transient--argument-language)
   (nix-converter-transient--argument-sort-iterators)
   (nix-converter-transient--argument-unsafe-keys)
   (nix-converter-transient--argument-filename)]
  ["Run nix-converter"
   ("f" "Output into a file" nix-converter-transient--to-file)
   ("b" "Output into a temporary buffer" nix-converter-transient--to-temporary-buffer)
   ("r" "Replace region" nix-converter-transient--to-region)])

(defun nix-converter-transient--read-choice (choices prompt initial-input history)
  "Ask user for a configuration language then return it."
  (completing-read (format-prompt prompt choices)
		   choices nil t initial-input history))

(defun nix-converter-transient--read-sort-iterators (prompt initial-input history)
  "Ask user for the sort-iterators command line flag then return it."
  (nix-converter-transient--read-choice nix-converter-transient--sort-iterators
					prompt initial-input history))

(defun nix-converter-transient--read-language (prompt initial-input history)
  "Ask user for a configuration language then return it."
  (nix-converter-transient--read-choice nix-converter-transient--languages
					prompt initial-input history))

(cl-defun nix-converter-transient--exec (&key string-or-nil if-success arguments)
  "Execute a nix-converter command with given ARGUMENTS. STRING-OR-NIL is a
string or a nil value, it's wrote to the process stdin if it has string
type. IF-SUCCESS is an optional function called if non-nil and has
function type."
  (let ((process (make-process
		  :name nix-converter-transient-executable-path
		  :buffer (generate-new-buffer "*nix-converter-transient exec*")
		  :command (append (list nix-converter-transient-executable-path)
				   arguments nix-converter-transient-extra-arguments)
                  :connection-type 'pipe
		  :sentinel (lambda (proc _)
			      (let* ((status (process-exit-status proc))
				     (buffer (process-buffer proc))
				     (stdout (with-current-buffer buffer
					       (buffer-string))))
				(with-current-buffer buffer
				  (kill-buffer))
				(unless (equal status 0)
				  (error "%s failed with status code %s" proc status))
				(when (functionp if-success)
				  (funcall if-success proc stdout)))))))
    (when (stringp string-or-nil)
      (process-send-string process string-or-nil)
      (process-send-eof process))))

(cl-defun nix-converter-transient--exec-helper (&key if-success)
  "Helper function for `nix-converter-transient--exec'."
  (let* ((arguments (nix-converter-transient--arguments))
	 (string-or-nil (nix-converter-transient--string-or-nil arguments)))
    (nix-converter-transient--exec
     :string-or-nil string-or-nil
     :if-success if-success
     :arguments arguments)))

(defun nix-converter-transient--get-active-region-content ()
  "Return the text of the active region, else nil."
  (when-let* ((_ (region-active-p))
              (beg (region-beginning))
              (end (region-end))
              (contents (buffer-substring-no-properties beg end))
              (_ (not (string-blank-p contents))))
    (string-trim contents)))

(defun nix-converter-transient--arguments ()
  "Returns the current transient arguments. Returns nil if this function is
not called from a Transient suffix."
  (flatten-list (and transient-current-command
		     (transient-args transient-current-command))))

(defun nix-converter-transient--string-or-nil (arguments)
  "Returns a string if the region is active and marked. Returns nil if
--filename= exists in arguments. Otherwise, a user error is signaled."
  (let* ((has-filename-arg-p (lambda (elt)
			      (and (stringp elt) (string-prefix-p "--filename=" elt))))
	(has-filename-arg (any has-filename-arg-p arguments)))
    (cond (has-filename-arg nil)
	  ((use-region-p) (nix-converter-transient--get-active-region-content))
	  (t (user-error "You must set the flag --filename or an active region.")))))

(defun nix-converter-transient--to-file (to-file)
  "Write the conversion result to a file."
  (interactive (list (read-file-name "Filename: ")))
  (nix-converter-transient--exec-helper
   :if-success (lambda (_ stdout)
                 (with-temp-file to-file
		   (insert stdout)))))

(defun nix-converter-transient--to-region ()
  "Write the conversion result the active region."
  (interactive)
  (nix-converter-transient--exec-helper
   :if-success (lambda (_ stdout)
		 (when-let* ((_ (use-region-p))
			     (beg (region-beginning))
			     (end (region-end)))
		   (delete-region beg end)
		   (insert stdout)))))

(defun nix-converter-transient--to-temporary-buffer ()
  "Write the conversion result a temporary buffer."
  (interactive)
  (nix-converter-transient--exec-helper
   :if-success (lambda (_ stdout)
		 (with-output-to-temp-buffer nix-converter-transient-buffer-name
		   (pop-to-buffer nix-converter-transient-buffer-name)
		   (insert stdout)))))

(provide 'nix-converter-transient)

;;; nix-converter-transient.el ends here
