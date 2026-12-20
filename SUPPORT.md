# Getting help

Search [existing issues](https://github.com/mxhm11cr/WinShell/issues) first and
add your details to a matching report instead of opening a duplicate.

## If your Mac is stuck

- Press **Ctrl + Option + Cmd + Esc** to restore the normal macOS desktop.
- Or open Terminal (Cmd + Space, "Terminal") and run:
  `bash ~/Library/Application\ Support/WinShell/emergency-restore.sh`

## What to include in a report

- WinShell version (Settings → WinShell → About), macOS version and Mac model.
- Exact steps, what you expected and what happened; a screenshot or a short
  screen recording if it is a visual problem.
- The output of `~/Library/Application\ Support/WinShell/bin/winshell status`.
- The logs from `~/Library/Application Support/WinShell/`: `shell.log`,
  `watchdog.log` and `transactions.log`.

Review files before uploading. Do not post passwords, Wi‑Fi keys, Apple Account
details or unrelated personal files. WinShell is in active development, so
reports need time to reproduce and fix.
